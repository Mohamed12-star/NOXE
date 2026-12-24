// Laboratoire du Casino : simulations, stratégies, anomalies, Provably Fair,
// moteur Mines. Chaque test compare un calcul à une valeur exacte connue ou à
// la théorie, avec une marge statistique explicite.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/anomaly.dart';
import 'package:noxe/casino_math/apple_engine.dart';
import 'package:noxe/casino_math/mines_engine.dart';
import 'package:noxe/casino_math/provably_fair.dart';
import 'package:noxe/casino_math/simulation_lab.dart';
import 'package:noxe/casino_math/strategy_lab.dart';

double _choose(int n, int k) {
  var r = 1.0;
  for (var i = 0; i < k; i++) {
    r = r * (n - i) / (i + 1);
  }
  return r;
}

void main() {
  group('Simulation Crash', () {
    const targets = [1.2, 1.5, 2.0, 3.0, 5.0, 10.0];
    final r = runCrashLab(const CrashLabParams(rtp: 0.97, targets: targets, n: 200000, strategyTarget: 2));

    test('fréquences simulées compatibles avec P(M ≥ x) = r / x', () {
      for (final t in r.targets) {
        expect(t.theory, closeTo(0.97 / t.target, 1e-12));
        expect(t.z.abs(), lessThan(4), reason: 'cible ${t.target}');
      }
    });

    test('distribution : le χ² ne rejette pas la loi théorique', () {
      expect(r.fit.p, greaterThan(0.001));
    });

    test('espérance et écart-type du gain : formules exactes', () {
      // x = 2, p = 0,485 : E = 2p − 1 = −0,03 ; σ = 2·√(p(1 − p)).
      expect(r.theoryMeanReturn, closeTo(-0.03, 1e-12));
      expect(r.theorySdReturn, closeTo(2 * math.sqrt(0.485 * 0.515), 1e-12));
      expect(r.theoryMeanReturn, inInclusiveRange(r.meanReturnCi.low - 0.005, r.meanReturnCi.high + 0.005));
      expect(r.sdReturn, closeTo(r.theorySdReturn, 0.01));
      expect(r.simulatedRtp, closeTo(0.97, 0.015));
    });

    test('quantiles : médiane ≈ r / 0,5 = 1,94', () {
      final median = r.quantiles.firstWhere((q) => q.q == 0.5);
      expect(median.theory, closeTo(1.94, 1e-9));
      expect(median.simulated, closeTo(1.94, 0.03));
    });

    test('reproductible : même graine, même résultat', () {
      final a = runCrashLab(const CrashLabParams(rtp: 0.97, targets: targets, n: 5000, seed: 7));
      final b = runCrashLab(const CrashLabParams(rtp: 0.97, targets: targets, n: 5000, seed: 7));
      expect(a.meanReturn, b.meanReturn);
      expect([for (final t in a.targets) t.hits], [for (final t in b.targets) t.hits]);
    });

    test('plafond : aucun tirage au-delà du multiplicateur maximal', () {
      final rnd = math.Random(1);
      for (var i = 0; i < 100000; i++) {
        final m = sampleCrash(rnd, 0.97, cap: 100);
        expect(m >= 1 && m <= 100, isTrue);
      }
    });

    test('performance : 1 000 000 de simulations en moins de 5 s', () {
      final w = Stopwatch()..start();
      final big = runCrashLab(const CrashLabParams(rtp: 0.97, targets: targets, n: 1000000));
      w.stop();
      expect(w.elapsedMilliseconds, lessThan(5000));
      expect(big.targets.first.z.abs(), lessThan(4));
    });
  });

  group('Mines', () {
    const c = MinesConfig(cells: 25, mines: 3, rtp: 0.97);

    test('survie = C(N − m, k) / C(N, k)', () {
      expect(c.survival(1), closeTo(22 / 25, 1e-12));
      for (final k in [2, 5, 10, 22]) {
        expect(c.survival(k), closeTo(_choose(22, k) / _choose(25, k), 1e-12));
      }
      expect(c.survival(23), 0);
    });

    test('espérance = RTP − 1 pour tout nombre de cases', () {
      for (final s in minesTable(c)) {
        expect(s.expectedValue, closeTo(-0.03, 1e-12));
      }
    });

    test('simulation compatible avec la loi exacte', () {
      final r = runMinesLab(const MinesLabParams(config: c, picks: 5, n: 200000));
      for (final s in r.steps) {
        expect(s.theory, closeTo(c.survival(s.step), 1e-12));
        expect(s.theory, inInclusiveRange(s.ci.low - 0.003, s.ci.high + 0.003));
      }
      expect(r.theoryMeanReturn, closeTo(-0.03, 1e-12));
    });
  });

  group('Apple of Fortune', () {
    const rows = [
      AppleRow(cells: 5, losing: 1, multiplier: 1.21),
      AppleRow(cells: 5, losing: 1, multiplier: 1.51),
      AppleRow(cells: 5, losing: 1, multiplier: 1.89),
    ];

    test('atteinte des rangées : 0,8^k', () {
      final r = runAppleLab(const AppleLabParams(rows: rows, stopAt: 3, n: 200000));
      for (final s in r.steps) {
        expect(s.theory, closeTo(math.pow(0.8, s.step), 1e-12));
        expect(s.theory, inInclusiveRange(s.ci.low - 0.003, s.ci.high + 0.003));
      }
      // E = 0,8³ × 1,89 − 1.
      expect(r.theoryMeanReturn, closeTo(0.512 * 1.89 - 1, 1e-12));
    });
  });

  group('Stratégies', () {
    test('session sur une suite connue : gains, drawdown', () {
      final o = playSession([1.0, 3.0, 1.5, 2.0], const StrategySpec(target: 2, bankroll: 5, rounds: 4));
      expect(o.profit, 0);
      expect(o.bets, 4);
      expect(o.maxDrawdown, 1);
      expect(o.ruined, isFalse);
    });

    test('ruine détectée', () {
      final o = playSession([1.0, 1.0, 5.0], const StrategySpec(target: 2, bankroll: 2, rounds: 3));
      expect(o.ruined, isTrue);
      expect(o.bets, 2);
    });

    test('stop-loss respecté', () {
      final o = playSession(List.filled(20, 1.0), const StrategySpec(target: 2, bankroll: 20, rounds: 20, stopLoss: 5));
      expect(o.profit, -5);
      expect(o.bets, 5);
    });

    test('simulation : moyenne compatible avec R·s·(r − 1)', () {
      const s = StrategySpec(target: 3, bankroll: 1000, rounds: 100);
      final r = simulateStrategy(s, rtp: 0.97, paths: 4000);
      expect(r.theoryMean, closeTo(-3, 1e-9));
      // σ = √(R·r·(x − r)) = √(100·0,97·2,03).
      expect(r.theorySd, closeTo(math.sqrt(100 * 0.97 * 2.03), 1e-9));
      expect((r.meanProfit - r.theoryMean).abs(), lessThan(4 * r.theorySd / math.sqrt(4000)));
      expect(r.sdProfit, closeTo(r.theorySd, r.theorySd * 0.06));
      expect(r.probRuin, 0);
    });

    test('historique : tranches sans chevauchement, nul si trop court', () {
      const s = StrategySpec(target: 2, rounds: 50);
      expect(backtestStrategy(List.filled(49, 2.0), s, rtp: 0.97), isNull);
      final r = backtestStrategy(List.filled(160, 2.0), s, rtp: 0.97)!;
      expect(r.scenarios, 3);
      expect(r.meanProfit, 50);
    });
  });

  group('Anomalies', () {
    List<double> fair(int n, int seed) {
      final rnd = math.Random(seed);
      return [for (var i = 0; i < n; i++) sampleCrash(rnd, 0.97)];
    }

    test('données conformes : aucune alerte statistique', () {
      final r = crashDataQuality(fair(3000, 11), rtp: 0.97);
      expect(r.anomalies.where((a) => a.level == AnomalyLevel.alert), isEmpty);
      expect(r.statTests, 3);
      expect(r.alpha, closeTo(0.05 / 3, 1e-12));
    });

    test('double import détecté', () {
      final xs = fair(400, 3);
      final r = crashDataQuality([...xs, ...xs.sublist(100, 150)], rtp: 0.97);
      expect(r.anomalies.any((a) => a.code == 'duplicates' && a.level == AnomalyLevel.alert), isTrue);
    });

    test('valeurs manquantes, incohérentes, trop précises', () {
      final r = crashDataQuality([null, 0.5, 1.234, ...fair(50, 2)], rtp: 0.97);
      final codes = r.anomalies.map((a) => a.code).toSet();
      expect(codes.containsAll(['missing', 'invalid', 'precision']), isTrue);
      expect(r.usable, 51);
    });

    test('collecte sélective (petits multiplicateurs oubliés) détectée', () {
      final biased = fair(3000, 5).where((m) => m >= 1.2 || m < 1.01).toList();
      final r = crashDataQuality(biased, rtp: 0.97);
      expect(r.anomalies.any((a) => a.code == 'distribution' && a.level == AnomalyLevel.alert), isTrue);
    });

    test('au-delà du maximum officiel', () {
      final r = crashDataQuality([1.5, 2.0, 50000], rtp: 0.97, maxMultiplier: 10000);
      expect(r.anomalies.any((a) => a.code == 'above_max'), isTrue);
    });

    test('Apple : observations hors grille et nombre de pommes incohérent', () {
      const rules = [AppleRow(cells: 5, losing: 1, multiplier: 1.21)];
      final r = appleDataQuality([
        (row: 1, losing: [2]),
        (row: 2, losing: [1]),
        (row: 1, losing: [1, 2]),
        (row: null, losing: const <int>[]),
      ], rules);
      final codes = r.anomalies.map((a) => a.code).toSet();
      expect(codes.containsAll(['invalid', 'rules', 'missing']), isTrue);
    });
  });

  group('Provably Fair', () {
    test('vecteurs de référence SHA-256 et SHA-512 (« abc »)', () {
      expect(sha256Hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(
        sha512Hex('abc'),
        'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a'
        '2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f',
      );
    });

    test('engagement vérifié, majuscules et espaces tolérés', () {
      final r = verifyFairness(
        serverSeed: 'abc',
        publishedServerHash: ' BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD ',
      );
      expect(r.verified, isTrue);
    });

    test('graine modifiée : échec', () {
      final r = verifyFairness(serverSeed: 'abd', publishedServerHash: sha256Hex('abc'));
      expect(r.verified, isFalse);
    });

    test('empreinte combinée = SHA-512(serveur + clients)', () {
      final r = verifyFairness(serverSeed: 'abc', clientSeeds: ['x', 'y'], publishedCombinedHash: sha512Hex('abcxy'));
      expect(r.checks.last.computed, sha512Hex('abcxy'));
      expect(r.verified, isTrue);
    });

    test('rien à comparer : pas de verdict inventé', () {
      expect(verifyFairness(serverSeed: 'abc').verified, isNull);
    });
  });
}
