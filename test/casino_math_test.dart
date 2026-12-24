// Tests des moteurs mathématiques du Casino sur des valeurs de référence
// (tables statistiques) et sur des données simulées selon la loi du jeu.
// Ces simulations servent UNIQUEMENT aux tests : l'app n'utilise que des
// parties réellement observées.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/apple_engine.dart';
import 'package:noxe/casino_math/crash_engine.dart';
import 'package:noxe/casino_math/stats.dart';

/// Tirage selon la loi Crash P(M ≥ x) = r/x (inversion : M = r/U, borné à 1).
List<double> simulateRounds(int n, {double rtp = 0.97, int seed = 1}) {
  final rnd = math.Random(seed);
  return [for (var i = 0; i < n; i++) math.max(1.0, ((rtp / (1 - rnd.nextDouble())) * 100).floor() / 100)];
}

void main() {
  group('Statistiques de référence', () {
    test('loi normale', () {
      expect(normalCdf(0), closeTo(0.5, 1e-7));
      expect(normalCdf(1.959964), closeTo(0.975, 1e-6));
      expect(twoSidedP(1.959964), closeTo(0.05, 1e-5));
    });

    test('intervalle de Wilson (5 sur 10)', () {
      final ci = wilson(5, 10);
      expect(ci.low, closeTo(0.2366, 1e-4));
      expect(ci.high, closeTo(0.7634, 1e-4));
    });

    test('test binomial exact (7 sur 10, p = 0,5)', () {
      expect(binomialTest(7, 10, 0.5), closeTo(0.34375, 1e-9));
    });

    test('p-valeurs du χ² (tables)', () {
      expect(chiSquareP(3.841459, 1), closeTo(0.05, 1e-5));
      expect(chiSquareP(11.0705, 5), closeTo(0.05, 1e-4));
      expect(chiSquareP(23.2093, 10), closeTo(0.01, 1e-4));
    });

    test('moyenne, variance, quantiles', () {
      expect(mean([1, 2, 3, 4]), 2.5);
      expect(variance([1, 2, 3, 4]), closeTo(5 / 3, 1e-12));
      expect(quantile([1, 2, 3, 4], 0.5), 2.5);
    });

    test('Brier et Log Loss', () {
      expect(brier([0.5, 0.5], [true, false]), 0.25);
      expect(logLoss([0.5, 0.5], [true, false]), closeTo(math.ln2, 1e-12));
    });

    test('test des runs : alternance parfaite = dépendance détectée', () {
      final alt = [for (var i = 0; i < 40; i++) i.isEven];
      expect(runsTest(alt).p, lessThan(0.001));
      expect(markov2(alt).p, lessThan(0.001));
    });

    test('la régression logistique apprend un vrai signal', () {
      final rnd = math.Random(3);
      final x = <List<double>>[], y = <bool>[];
      for (var i = 0; i < 400; i++) {
        final v = rnd.nextDouble() * 4 - 2;
        x.add([v]);
        y.add(rnd.nextDouble() < LogisticModel.sigmoid(2 * v));
      }
      final m = LogisticModel.fit(x, y);
      expect(m.predict([1.5]), greaterThan(0.85));
      expect(m.predict([-1.5]), lessThan(0.15));
    });
  });

  group('Moteur Crash', () {
    const cfg = CrashConfig(rtp: 0.97);
    final rounds = simulateRounds(5000);
    final a = analyzeCrash(rounds, cfg);

    test('la fréquence observée suit RTP / x', () {
      for (final t in a.targets) {
        expect(
          t.ci.low <= t.theoretical + 0.01 && t.theoretical - 0.01 <= t.ci.high,
          isTrue,
          reason: 'cible ${t.target}',
        );
      }
      expect(a.matchesTheory, isTrue);
    });

    test('l\'espérance vaut RTP − 1 pour toutes les cibles', () {
      for (final t in a.targets) {
        expect(t.expectedValue, closeTo(-0.03, 1e-9));
      }
    });

    test('des parties indépendantes passent les tests', () {
      expect(a.looksIndependent, isTrue);
    });

    test('le modèle ne bat pas la référence sur un générateur indépendant', () {
      expect(a.model, isNotNull);
      expect(a.model!.beatsBaseline, isFalse);
      expect(a.algorithm, contains('Loi théorique'));
      expect(a.nextProbability, closeTo(0.485, 1e-9));
    });

    test('pas de modèle sous 100 parties', () {
      final small = analyzeCrash(rounds.sublist(0, 50), cfg);
      expect(small.model, isNull);
      expect(small.modelSkippedReason, contains('100'));
    });

    test('Monte-Carlo : moyenne proche de l\'espérance exacte', () {
      final mc = simulateCrash(cfg, target: 2, rounds: 100, bankroll: 1e9, paths: 20000);
      expect(mc.exactMean, closeTo(-3, 1e-9));
      expect(mc.meanProfit, closeTo(mc.exactMean, 0.5));
      expect(mc.probRuin, 0);
    });

    test('sur une suite réellement dépendante, le modèle bat la référence', () {
      final rnd = math.Random(9);
      var prev = false;
      final chain = <double>[];
      for (var i = 0; i < 2000; i++) {
        prev = rnd.nextDouble() < (prev ? 0.8 : 0.2);
        chain.add(prev ? 3.0 : 1.1);
      }
      final r = analyzeCrash(chain, cfg);
      expect(r.model!.beatsBaseline, isTrue);
      expect(r.model!.skill, greaterThan(0.2));
    });

    test('une distribution truquée est détectée', () {
      final rigged = [for (var i = 0; i < 1000; i++) i.isEven ? 1.0 : 3.0];
      final r = analyzeCrash(rigged, cfg);
      expect(r.matchesTheory, isFalse);
      expect(r.looksIndependent, isFalse);
    });
  });

  group('Moteur Apple of Fortune', () {
    const rows = [AppleRow(cells: 5, losing: 1, multiplier: 1.21), AppleRow(cells: 5, losing: 2, multiplier: 2.02)];

    test('probabilités théoriques cumulées et espérance', () {
      final a = analyzeApple(rows, const []);
      expect(a.theory[0].cumulativeSurvival, closeTo(0.8, 1e-12));
      expect(a.theory[1].cumulativeSurvival, closeTo(0.48, 1e-12));
      expect(a.theory[1].expectedValue, closeTo(0.48 * 2.02 - 1, 1e-12));
    });

    test('un placement uniforme passe le test', () {
      final rnd = math.Random(5);
      final obs = [
        for (var i = 0; i < 400; i++) AppleObservation(1, [rnd.nextInt(5) + 1]),
      ];
      final a = analyzeApple(rows, obs);
      expect(a.observed.single.uniformLooksOk, isTrue);
      expect(a.observed.single.noRepeatEffect, isTrue);
      expect(a.looksFair, isTrue);
    });

    test('un placement biaisé est détecté', () {
      final obs = [
        for (var i = 0; i < 200; i++) AppleObservation(1, [i % 3 == 0 ? 2 : 1]),
      ];
      expect(analyzeApple(rows, obs).looksFair, isFalse);
    });
  });
}
