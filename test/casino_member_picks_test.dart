import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/apple_engine.dart';
import 'package:noxe/casino_math/game_catalog.dart';
import 'package:noxe/casino_math/hypotheses.dart';
import 'package:noxe/services/casino_data_repository.dart';
import 'package:noxe/services/casino_repository.dart';
import 'package:noxe/widgets/casino_analysis_view.dart';
import 'package:noxe/widgets/casino_member_picks.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  crashLadderTests();
  test('Apple of Fortune : pourries 1,1,1,1,2,2,2,3,3,4 et RTP 99 % redonnent l\'échelle publiée', () {
    var p = 1.0;
    for (var i = 0; i < 10; i++) {
      p *= (5 - appleOfFortuneLosing[i]) / 5;
      expect(constantRtpMultiplier(0.99, p), appleOfFortuneMultipliers[i], reason: 'rangée ${i + 1}');
    }
  });

  test('Valeurs de sites tiers : ESTIMÉE, jamais OFFICIELLE', () {
    for (final s in gameCatalog.values.where((s) => s.estimatedRtp != null)) {
      expect(s.rtpVerified && s.rtp == s.estimatedRtp, isFalse, reason: s.name);
      expect(s.estimateSource, isNotNull, reason: s.name);
    }
    final t = CasinoGameSettings.defaults('Thimbles');
    expect(t.rtpStatus.name, 'estimated');
    for (final b in t.customBets) {
      expect(b.probability * b.multiplier, closeTo(0.96, 1e-9), reason: b.label);
    }
    expect(oddsCoteBet(t.customBets)!.multiplier, 1.44, reason: 'le pari le plus probable');
  });

  test('drawCells : cases distinctes, dans la grille, toutes atteignables', () {
    final rng = math.Random(1);
    final seen = <int>{};
    for (var i = 0; i < 500; i++) {
      final p = drawCells(25, 3, rng);
      expect(p.length, 3);
      expect(p.toSet().length, 3);
      expect(p.every((c) => c >= 1 && c <= 25), isTrue);
      seen.addAll(p);
    }
    expect(seen.length, 25);
  });

  test('drawPath : une case par rangée, uniforme', () {
    final rows = List.generate(10, (_) => const AppleRow(cells: 5, losing: 1));
    final rng = math.Random(2);
    final counts = List.filled(6, 0);
    for (var i = 0; i < 5000; i++) {
      final p = drawPath(rows, rng);
      expect(p.length, 10);
      for (final c in p) {
        counts[c]++;
      }
    }
    for (var c = 1; c <= 5; c++) {
      expect(counts[c] / 50000, closeTo(0.2, 0.01));
    }
  });

  test('appleStopRow suit la cote N23', () {
    final rows = [for (var i = 1; i <= 10; i++) AppleRow(cells: 5, losing: 1, multiplier: 1.21 * i)];
    final a = analyzeApple(rows, const []);
    expect(appleStopRow(a), 1); // 0,8 au 1er rang, 0,64 au 2e
    final easy = analyzeApple([for (var i = 0; i < 5; i++) const AppleRow(cells: 20, losing: 1)], const []);
    expect(appleStopRow(easy), 4); // 0,95^4 = 0,81
  });

  const sizes = {'téléphone': Size(360, 760), 'ordinateur': Size(1200, 900)};
  final b = CasinoBookmaker(name: '1xBet', promoCode: 'N23');
  for (final e in sizes.entries) {
    testWidgets('Cartes membres sans débordement - ${e.key}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = e.value;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = CasinoGameSettings.defaults('Apple of Fortune');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  GameGuideCard(settings: s, bookmaker: b),
                  N23AccessGate(bookmaker: b, onConfirmed: () {}),
                  ApplePathCard(
                    rows: List.generate(10, (_) => const AppleRow(cells: 5, losing: 1)),
                    path: const [3, 1, 5, 2],
                  ),
                  const MinesPicksCard(cells: 25, picks: [4, 12, 19]),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Rangée 1'), findsOneWidget);
      expect(find.textContaining('code promo N23'), findsWidgets);
    });
  }

  testWidgets('La confirmation N23 est mémorisée', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var ok = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: N23AccessGate(bookmaker: b, onConfirmed: () => ok = true),
        ),
      ),
    );
    await tester.tap(find.text('Accéder aux pronostics'));
    await tester.pump();
    expect(ok, isFalse); // case non cochée
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Accéder aux pronostics'));
    await tester.pumpAndSettle();
    expect(ok, isTrue);
    expect(await hasConfirmedN23(b), isTrue);
  });
}

void crashLadderTests() {
  test('Plan Crash : heures croissantes, écarts par deux, ×10 et ×20 rares', () {
    final rng = math.Random(3);
    final now = DateTime(2026, 12, 24, 11, 33, 20);
    final all = <double>[];
    for (var k = 0; k < 2000; k++) {
      final plan = crashPlan(now, rng);
      expect(plan.length, 8);
      final wait = plan.first.at.difference(now).inSeconds;
      expect(wait, inInclusiveRange(crashFirstDelay.min, crashFirstDelay.max));
      expect(plan.every((s) => s.at.millisecond == 0), isTrue, reason: 'à la seconde');
      final gaps = [for (var i = 1; i < plan.length; i++) plan[i].at.difference(plan[i - 1].at)];
      for (var i = 0; i + 1 < gaps.length; i += 2) {
        expect(gaps[i], gaps[i + 1], reason: 'écarts par deux');
        expect(
          crashPlanGaps.any((b) => (gaps[i].inSeconds - b.inSeconds).abs() <= (b.inSeconds * crashGapJitter).round()),
          isTrue,
          reason: 'écart proche de 30 s, 1 min ou 2 min',
        );
      }
      all.addAll(plan.map((s) => s.target));
    }
    expect(all.every((x) => x >= 1.2 && x <= 5), isTrue);
    expect(
      all.every((x) => (x * 100).roundToDouble() == x * 100 || ((x * 100) - (x * 100).round()).abs() < 1e-6),
      isTrue,
      reason: 'au centième',
    );
    final n = all.length;
    expect(all.where((x) => x < 3).length / n, closeTo(0.80, 0.02));
    expect(all.where((x) => x >= 4).length / n, closeTo(0.07, 0.01));
    expect(all.where((x) => x != x.roundToDouble()).length / n, greaterThan(0.95), reason: 'avec des virgules');
  });

  test('Plan Crash : jamais au-delà du maximum du jeu', () {
    final plan = crashPlan(DateTime(2026), math.Random(1), count: 200, max: 2.5);
    expect(plan.every((s) => s.target <= 2.5), isTrue);
  });

  test('Plan Crash : les secondes varient', () {
    final plan = crashPlan(DateTime(2026, 12, 24, 11, 33, 20), math.Random(7), count: 50);
    expect(plan.map((s) => s.at.second).toSet().length, greaterThan(10));
  });

  test('Chance réelle d\'une cote Crash : RTP / cote', () {
    expect(crashChance(0.97, 2), closeTo(0.485, 1e-9));
    expect(crashChance(0.97, 1.2), closeTo(0.808, 0.001));
    expect(crashChance(0.97, 0.5), 1.0);
  });

  test('Heure affichée', () {
    expect(clockLabel(DateTime(2026, 1, 1, 11, 35)), '11:35:00');
    expect(clockLabel(DateTime(2026, 1, 1, 9, 5, 30)), '09:05:30');
  });
}
