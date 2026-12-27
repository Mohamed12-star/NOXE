import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../data/coupons.dart';
import '../models/match_model.dart';
import '../widgets/remote_image.dart';

/// Coupons published by the admin, stored in the Firestore `coupons`
/// collection (everyone can read, only the admin can write).
///
/// Each document: category (the menu title, e.g. "COTE 2+ VIP"), leagueName,
/// flagEmoji, time, homeTeam, awayTeam, predictionText, odds, status
/// ("pending" | "win" | "loss"), homeScore, awayScore, day, createdAt.
class CouponsRepository extends ChangeNotifier {
  final _collection = FirebaseFirestore.instance.collection('coupons');
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  /// Matches by category, newest first.
  final Map<String, List<MatchModel>> _byCategory = {};
  final Map<String, String> _dayById = {};
  // Date a coupon got its result (or was created): history older than
  // [historyDays] days is hidden from users.
  final Map<String, DateTime> _refDate = {};
  static const historyDays = 30;
  bool _loaded = false;

  bool get loaded => _loaded;

  // Booking code (bookmaker + code) of each category's current slip, from the
  // Firestore `coupon_codes` collection (document id = category title).
  final _codes = FirebaseFirestore.instance.collection('coupon_codes');
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _codesSubscription;
  final Map<String, ({String bookmaker, String code})> _bookingCodes = {};

  CouponsRepository() {
    _subscription = _collection
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen(
          _onSnapshot,
          onError: (_) {
            // Offline / permission problem: keep what we have.
          },
        );
    _codesSubscription = _codes.snapshots().listen((snapshot) {
      _bookingCodes.clear();
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final code = ((data['code'] as String?) ?? '').trim();
        if (code.isEmpty) continue;
        _bookingCodes[doc.id] = (bookmaker: ((data['bookmaker'] as String?) ?? '').trim(), code: code);
      }
      notifyListeners();
    }, onError: (_) {});
  }

  /// The booking code set for [category], or null when there is none (then
  /// nothing is shown to users).
  ({String bookmaker, String code})? bookingCodeFor(String category) => _bookingCodes[category];

  Future<void> setBookingCode(String category, String bookmaker, String code) {
    return _codes.doc(category).set({
      'bookmaker': bookmaker,
      'code': code.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeBookingCode(String category) => _codes.doc(category).delete();

  void _onSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
    _byCategory.clear();
    _dayById.clear();
    _refDate.clear();
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final category = (data['category'] as String?) ?? '';
      if (category.isEmpty) continue;
      _byCategory.putIfAbsent(category, () => []).add(_fromData(doc.id, data));
      _dayById[doc.id] = (data['day'] as String?) ?? '';
      final ts = (data['settledAt'] ?? data['createdAt']);
      _refDate[doc.id] = ts is Timestamp ? ts.toDate() : DateTime.now();
    }
    _loaded = true;
    notifyListeners();
    // Logos des pronostics du jour téléchargés à l'avance : la liste
    // s'ouvre avec ses logos, sans attendre.
    for (final list in _byCategory.values) {
      for (final m in list) {
        if (m.status != MatchResultStatus.pending) continue;
        ImageLoader.prefetch(m.leagueLogoUrl);
        ImageLoader.prefetch(m.homeTeam.logoUrl);
        ImageLoader.prefetch(m.awayTeam.logoUrl);
      }
    }
  }

  /// Everything in a category (used by the admin screen).
  List<MatchModel> allFor(String category) => List.unmodifiable(_byCategory[category] ?? const <MatchModel>[]);

  CategoryCoupons categoryCoupons(String category) {
    final all = _byCategory[category] ?? const <MatchModel>[];
    final recent = all.where((m) => m.status == MatchResultStatus.pending).toList();
    final limit = DateTime.now().subtract(const Duration(days: historyDays));
    final history = all
        .where((m) => m.status != MatchResultStatus.pending && (_refDate[m.id] ?? DateTime.now()).isAfter(limit))
        .toList();
    final booking = _bookingCodes[category];
    return CategoryCoupons(
      recent: recent,
      history: history,
      recentDateLabel: _label(recent),
      historyDateLabel: _label(history),
      // Only shown while there are pending predictions to play it on.
      bookmaker: recent.isEmpty ? '' : (booking?.bookmaker ?? ''),
      bookingCode: recent.isEmpty ? '' : (booking?.code ?? ''),
    );
  }

  String _label(List<MatchModel> matches) {
    if (matches.isEmpty) return _today();
    final day = _dayById[matches.first.id];
    return (day == null || day.isEmpty) ? _today() : day;
  }

  static String today() => _today();

  static String _today() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(now.day)}.${two(now.month)}.${now.year}';
  }

  MatchModel _fromData(String id, Map<String, dynamic> data) {
    MatchResultStatus status;
    switch (data['status']) {
      case 'win':
        status = MatchResultStatus.win;
      case 'loss':
        status = MatchResultStatus.loss;
      default:
        status = MatchResultStatus.pending;
    }
    return MatchModel(
      id: id,
      leagueName: (data['leagueName'] as String?) ?? '',
      flagEmoji: (data['flagEmoji'] as String?) ?? '',
      leagueLogoUrl: (data['leagueLogo'] as String?) ?? '',
      time: (data['time'] as String?) ?? '',
      status: status,
      homeTeam: _team((data['homeTeam'] as String?) ?? '', (data['homeLogo'] as String?) ?? ''),
      awayTeam: _team((data['awayTeam'] as String?) ?? '', (data['awayLogo'] as String?) ?? ''),
      homeScore: (data['homeScore'] as num?)?.toInt() ?? -1,
      awayScore: (data['awayScore'] as num?)?.toInt() ?? -1,
      isFavorite: false,
      resultText: (data['resultText'] as String?) ?? '',
      analysis: (data['analysis'] as String?) ?? '',
      confidence: (data['confidence'] as num?)?.toInt() ?? 0,
      alternative: (data['alternative'] as String?) ?? '',
      // A label that isn't a translation key is displayed as written.
      prediction: PredictionModel(
        labelKey: (data['predictionText'] as String?) ?? '',
        odds: (data['odds'] as num?)?.toDouble() ?? 0,
      ),
    );
  }

  static const List<Color> _palette = [
    Color(0xFF1565C0),
    Color(0xFF2E7D32),
    Color(0xFFC62828),
    Color(0xFF6A1B9A),
    Color(0xFFEF6C00),
    Color(0xFF00838F),
    Color(0xFF212121),
  ];

  TeamModel _team(String name, String logoUrl) {
    final letters = name.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ0-9]'), '');
    final initials = letters.isEmpty
        ? '?'
        : letters.substring(0, letters.length < 3 ? letters.length : 3).toUpperCase();
    return TeamModel(
      name: name,
      initials: initials,
      logoColor: _palette[name.hashCode.abs() % _palette.length],
      logoUrl: logoUrl,
    );
  }

  // ---- Admin writes (also enforced by firestore.rules) ----

  Future<void> add({
    required String category,
    required String leagueName,
    required String flagEmoji,
    required String time,
    required String homeTeam,
    required String awayTeam,
    required String predictionText,
    required double odds,
    String leagueLogo = '',
    String homeLogo = '',
    String awayLogo = '',
    String analysis = '',
    int confidence = 0,
    String alternative = '',
    String source = '',
  }) {
    return _collection.add({
      if (analysis.isNotEmpty) 'analysis': analysis,
      if (confidence > 0) 'confidence': confidence,
      if (alternative.isNotEmpty) 'alternative': alternative,
      if (source.isNotEmpty) 'source': source,
      'category': category,
      'leagueName': leagueName,
      'flagEmoji': flagEmoji,
      'leagueLogo': leagueLogo,
      'homeLogo': homeLogo,
      'awayLogo': awayLogo,
      'time': time,
      'homeTeam': homeTeam,
      'awayTeam': awayTeam,
      'predictionText': predictionText,
      'odds': odds,
      'status': 'pending',
      'homeScore': -1,
      'awayScore': -1,
      'day': _today(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setResult(String id, MatchResultStatus status, String resultText) {
    return _collection.doc(id).update({
      'resultText': status == MatchResultStatus.pending ? '' : resultText.trim(),
      'status': switch (status) {
        MatchResultStatus.win => 'win',
        MatchResultStatus.loss => 'loss',
        MatchResultStatus.pending => 'pending',
      },
      // Result date + deletion date (usable with a Firestore TTL policy on `expireAt`).
      'settledAt': status == MatchResultStatus.pending ? FieldValue.delete() : FieldValue.serverTimestamp(),
      'expireAt': status == MatchResultStatus.pending
          ? FieldValue.delete()
          : Timestamp.fromDate(DateTime.now().add(const Duration(days: historyDays))),
    });
  }

  /// Edit an existing coupon (teams, prediction, odds, logos...).
  Future<void> update(
    String id, {
    required String category,
    required String leagueName,
    required String flagEmoji,
    required String time,
    required String homeTeam,
    required String awayTeam,
    required String predictionText,
    required double odds,
    String leagueLogo = '',
    String homeLogo = '',
    String awayLogo = '',
  }) {
    return _collection.doc(id).update({
      'category': category,
      'leagueName': leagueName,
      'flagEmoji': flagEmoji,
      'leagueLogo': leagueLogo,
      'homeLogo': homeLogo,
      'awayLogo': awayLogo,
      'time': time,
      'homeTeam': homeTeam,
      'awayTeam': awayTeam,
      'predictionText': predictionText,
      'odds': odds,
    });
  }

  /// Deletes the finished coupons older than [historyDays] days (admin tool).
  Future<int> purgeOldHistory() async {
    final limit = DateTime.now().subtract(const Duration(days: historyDays));
    var count = 0;
    for (final list in _byCategory.values) {
      for (final m in list) {
        if (m.status == MatchResultStatus.pending) continue;
        if ((_refDate[m.id] ?? DateTime.now()).isBefore(limit)) {
          await _collection.doc(m.id).delete();
          count++;
        }
      }
    }
    return count;
  }

  Future<void> remove(String id) => _collection.doc(id).delete();

  @override
  void dispose() {
    _codesSubscription?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}

final CouponsRepository couponsRepository = CouponsRepository();
