import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/challenge_model.dart';

/// Défi Montant publié par l'admin, stocké dans la collection Firestore
/// `challenges` (tout le monde lit, seul l'admin écrit).
///
/// Deux documents : `recent` (défi en cours) et `history` (défi terminé).
/// Champs : minStakeFcfa, dailyOdds, finalGoalFcfa, durationDays,
/// days = [{odds: nombre ou null, status: 'pending'|'inProgress'|'validated'}].
class ChallengeRepository extends ChangeNotifier {
  final _collection = FirebaseFirestore.instance.collection('challenges');
  // ignore: unused_field
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  final Map<String, ChallengeModel> _byId = {};

  ChallengeRepository() {
    _subscription = _collection.snapshots().listen((snapshot) {
      _byId.clear();
      for (final doc in snapshot.docs) {
        final model = _parse(doc.data());
        if (model != null) _byId[doc.id] = model;
      }
      notifyListeners();
    }, onError: (_) {});
  }

  /// Coupon category holding the matches of one day of a challenge
  /// (`id` = 'recent' or 'history'). These coupons live in the `coupons`
  /// collection, like any other category.
  static String dayCategory(String id, int day) => 'MONTANT-$id-J$day';

  /// null = aucun défi publié (rien à montrer aux utilisateurs).
  ChallengeModel? challengeFor(String id) => _byId[id];

  static ChallengeModel? _parse(Map<String, dynamic> data) {
    final duration = (data['durationDays'] as num?)?.toInt() ?? 0;
    if (duration <= 0) return null;
    final rawDays = (data['days'] as List?) ?? const [];
    final days = <ChallengeDayModel>[];
    for (var i = 0; i < duration; i++) {
      final raw = i < rawDays.length && rawDays[i] is Map
          ? Map<String, dynamic>.from(rawDays[i] as Map)
          : const <String, dynamic>{};
      days.add(
        ChallengeDayModel(
          dayNumber: i + 1,
          odds: (raw['odds'] as num?)?.toDouble(),
          status: ChallengeDayStatus.values.firstWhere(
            (s) => s.name == raw['status'],
            orElse: () => ChallengeDayStatus.pending,
          ),
        ),
      );
    }
    return ChallengeModel(
      minStakeFcfa: (data['minStakeFcfa'] as num?)?.toInt() ?? 0,
      dailyOdds: (data['dailyOdds'] as num?)?.toDouble() ?? 0,
      finalGoalFcfa: (data['finalGoalFcfa'] as num?)?.toInt() ?? 0,
      durationDays: duration,
      days: days,
    );
  }

  Future<void> save(String id, ChallengeModel c) {
    return _collection.doc(id).set({
      'minStakeFcfa': c.minStakeFcfa,
      'dailyOdds': c.dailyOdds,
      'finalGoalFcfa': c.finalGoalFcfa,
      'durationDays': c.durationDays,
      'days': [
        for (final d in c.days) {'odds': d.odds, 'status': d.status.name},
      ],
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> remove(String id) => _collection.doc(id).delete();
}

final ChallengeRepository challengeRepository = ChallengeRepository();
