import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

enum RedeemStatus { success, restored, invalid, alreadyUsed, expired, signedOut, network, error }

class RedeemResult {
  final RedeemStatus status;
  final int days;
  const RedeemResult(this.status, [this.days = 0]);
}

class _InvalidKey implements Exception {}

class _UsedKey implements Exception {}

class _ExpiredKey implements Exception {}

/// Outcome of the Firestore transaction.
class _Redeemed {
  final bool restored;
  final int days;
  final DateTime expiresAt;
  const _Redeemed(this.restored, this.days, this.expiresAt);
}

/// VIP access linked to the user's account.
///
/// Payments go through SasPay: the server binds a key to the account once
/// SasPay confirms (see PaymentService). Keys sold earlier are entered by hand:
/// in the app. The key is bound to their account in the Firestore
/// `activation_keys` collection (uid + e-mail + end date), so the subscription
/// follows them on any phone or after a reinstall: signing in again is enough.
/// A key can only be activated by one account, so it can't be shared.
class VipController extends ChangeNotifier {
  static const keyLength = 12;

  StreamSubscription<User?>? _authSubscription;
  String? _uid;
  DateTime? _vipUntil;
  // Key whose end is [_vipUntil]: new days are stacked on it (checked by the
  // Firestore rules).
  String? _vipKeyId;

  DateTime? get vipUntil => _vipUntil;

  bool get isVip => _vipUntil != null && _vipUntil!.isAfter(DateTime.now());

  /// Call once at startup, after `Firebase.initializeApp`.
  void listenToAuth() {
    _authSubscription?.cancel();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(_onUser);
    _onUser(FirebaseAuth.instance.currentUser);
  }

  Future<void> _onUser(User? user) async {
    _uid = user?.uid;
    if (user == null) {
      _vipUntil = null;
      _vipKeyId = null;
      notifyListeners();
      return;
    }
    await refresh();
  }

  /// Reads the subscriptions bound to the current account.
  Future<void> refresh() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('activation_keys')
          .where('uid', isEqualTo: uid)
          .get();
      DateTime? latest;
      String? latestId;
      for (final doc in snapshot.docs) {
        final stamp = doc.data()['expiresAt'];
        if (stamp is Timestamp) {
          final end = stamp.toDate();
          if (latest == null || end.isAfter(latest)) {
            latest = end;
            latestId = doc.id;
          }
        }
      }
      if (_uid != uid) return; // account changed while loading
      _vipUntil = latest;
      _vipKeyId = latestId;
      notifyListeners();
    } catch (_) {
      // Offline: keep what we have.
    }
  }

  /// "N23-ABCD-EFGH-JKLM" / "abcd efgh jklm" -> "ABCDEFGHJKLM".
  static String normalizeKey(String input) {
    var key = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (key.length == keyLength + 3 && key.startsWith('N23')) {
      key = key.substring(3);
    }
    return key;
  }

  Future<RedeemResult> redeem(String input) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const RedeemResult(RedeemStatus.signedOut);
    final key = normalizeKey(input);
    if (key.length != keyLength) return const RedeemResult(RedeemStatus.invalid);

    try {
      final firestore = FirebaseFirestore.instance;
      final ref = firestore.collection('activation_keys').doc(key);
      final stackOn = isVip ? _vipKeyId : null;
      final base = stackOn != null ? _vipUntil! : DateTime.now();

      final result = await firestore.runTransaction<_Redeemed>((tx) async {
        final snapshot = await tx.get(ref);
        if (!snapshot.exists) throw _InvalidKey();
        final data = snapshot.data()!;
        final days = (data['days'] as num).toInt();

        if (data['used'] != true) {
          // First use: bind the key to this account. If a subscription is
          // already running, the new days are added after it.
          final expiresAt = base.add(Duration(days: days));
          tx.update(ref, {
            'used': true,
            'usedAt': FieldValue.serverTimestamp(),
            'expiresAt': Timestamp.fromDate(expiresAt),
            'uid': user.uid,
            'email': user.email ?? '',
            'stackedOn': ?stackOn,
          });
          return _Redeemed(false, days, expiresAt);
        }

        // Already used: fine if it's this account's own key, never otherwise.
        if (data['uid'] != user.uid) throw _UsedKey();
        final stamp = data['expiresAt'];
        if (stamp is! Timestamp) throw _UsedKey();
        final expiresAt = stamp.toDate();
        if (!expiresAt.isAfter(DateTime.now())) throw _ExpiredKey();
        return _Redeemed(true, days, expiresAt);
      });

      if (!isVip || result.expiresAt.isAfter(_vipUntil!)) {
        _vipUntil = result.expiresAt;
        _vipKeyId = key;
      }
      notifyListeners();
      return RedeemResult(result.restored ? RedeemStatus.restored : RedeemStatus.success, result.days);
    } on _InvalidKey {
      return const RedeemResult(RedeemStatus.invalid);
    } on _UsedKey {
      return const RedeemResult(RedeemStatus.alreadyUsed);
    } on _ExpiredKey {
      return const RedeemResult(RedeemStatus.expired);
    } on FirebaseException catch (e) {
      // The rules refuse to show a key already bound to another account.
      if (e.code == 'permission-denied') return const RedeemResult(RedeemStatus.alreadyUsed);
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        return const RedeemResult(RedeemStatus.network);
      }
      return const RedeemResult(RedeemStatus.error);
    } catch (_) {
      return const RedeemResult(RedeemStatus.error);
    }
  }
}

final VipController vipController = VipController();
