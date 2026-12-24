// Tests v3.2 : statuts des valeurs, règles provisoires (hypothèses), validation
// des paramètres, historique, RTP estimé et modèles Provably Fair génériques.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/apple_engine.dart';
import 'package:noxe/casino_math/crash_engine.dart';
import 'package:noxe/casino_math/game_catalog.dart';
import 'package:noxe/casino_math/hypotheses.dart';
import 'package:noxe/casino_math/odds_engine.dart';
import 'package:noxe/casino_math/provably_fair.dart';
import 'package:noxe/casino_math/simulation_lab.dart';
import 'package:noxe/casino_math/value_status.dart';
import 'package:noxe/services/casino_data_repository.dart';
import 'package:noxe/services/casino_validation.dart';

void main() {
  group('Statuts', () {
    test('Un calcul hérite du statut le plus faible de ses entrées', () {
      expect(derivedStatus([ValueStatus.official]), ValueStatus.calculated);
      expect(derivedStatus([ValueStatus.official, ValueStatus.hypothesis]), ValueStatus.hypothesis);
      expect(derivedStatus([ValueStatus.estimated, ValueStatus.calculated]), ValueStatus.estimated);
      expect(derivedStatus([ValueStatus.unknown, ValueStatus.hypothesis]), ValueStatus.unknown);
      expect(ValueStatus.hypothesis.confirmed, isFalse);
      expect(ValueStatus.official.label, 'OFFICIELLE');
      expect(RtpOrigin.assumption.status, ValueStatus.hypothesis);
      expect(RtpOrigin.estimated.status, ValueStatus.estimated);
      expect(RtpOrigin.publisher.status, ValueStatus.official);
    });

    test('Chaque jeu du catalogue a un moteur et des règles exploitables', () {
      for (final sheet in gameCatalog.values) {
        final s = CasinoGameSettings.defaults(sheet.name);
        expect(s.engine, isNot(CasinoEngine.none), reason: sheet.name);
        expect(s.rulesReady, isTrue, reason: sheet.name);
        expect(s.rulesNote, isNotEmpty, reason: sheet.name);
        expect(validateSettings(s, sheet).where((i) => i.level == IssueLevel.error), isEmpty, reason: sheet.name);
        // Une hypothèse n'est jamais marquée officielle.
        if (!sheet.rtpVerified) {
          expect(
            s.rtpStatus,
            sheetForGame(sheet.name).estimatedRtp != null ? ValueStatus.estimated : ValueStatus.hypothesis,
            reason: sheet.name,
          );
        }
      }
    });
  });

  group('Règles provisoires', () {
    test('Apple of Fortune : échelle ESTIMÉE (sources tierces), pourries CALCULÉES', () {
      final h = defaultRulesFor(sheetForGame('Apple of Fortune'), 0.97);
      expect(h.status, ValueStatus.estimated);
      expect(h.rows.map((r) => r.multiplier).toList(), appleOfFortuneMultipliers);
      expect(h.rows.map((r) => r.losing).toList(), [1, 1, 1, 1, 2, 2, 2, 3, 3, 4]);
      expect(h.justification, startsWith('ESTIMÉE'));
    });

    test('Grille sans échelle connue : multiplicateurs CALCULÉS = ⌊100·RTP / P⌋ / 100', () {
      final h = defaultRulesFor(sheetForGame('Towers'), 0.97);
      expect(h.status, ValueStatus.hypothesis);
      var p = 1.0;
      for (final r in h.rows) {
        p *= r.survival;
        final implied = r.multiplier * p;
        expect(implied, lessThanOrEqualTo(0.97 + 1e-9));
        expect(implied, greaterThan(0.97 - 0.01));
      }
    });

    test('Multiplicateurs saisis conservés, manquants calculés', () {
      final rows = rowsWithCalculatedMultipliers(
        const [AppleRow(cells: 5, losing: 1, multiplier: 1.3), AppleRow(cells: 5, losing: 1)],
        0.97,
      );
      expect(rows.first.multiplier, 1.3);
      expect(rows.last.multiplier, constantRtpMultiplier(0.97, 0.64));
    });

    test('Towers : 8 lignes de 4 cases (hypothèse)', () {
      final h = defaultRulesFor(sheetForGame('Towers'), 0.95);
      expect(h.rows.length, 8);
      expect(h.rows.every((r) => r.cells == 4 && r.losing == 1), isTrue);
    });

    test('Double : roue 7/7/1, RTP CALCULÉ 14/15 par couleur', () {
      final c = OddsConfig(kind: OddsKind.colors, colors: defaultRulesFor(sheetForGame('Double'), 0.97).colors);
      final r = wheelRtpRange(c)!;
      expect(r.min, closeTo(14 / 15, 1e-12));
      expect(r.max, closeTo(14 / 15, 1e-12));
    });

    test('Penalty : tirs successifs p = 0,5^k ; Penalty Duel : multiplicateurs officiels', () {
      final pen = defaultRulesFor(sheetForGame('Penalty'), 0.97).bets;
      expect(pen.length, 5);
      expect(pen[2].probability, 0.125);
      expect(pen[2].impliedRtp, lessThanOrEqualTo(0.97));
      final duel = defaultRulesFor(sheetForGame('Penalty Duel'), 0.9614).bets;
      expect([for (final b in duel) b.multiplier], [2, 3, 4, 6, 8, 9, 12, 15]);
    });

    test('King Thimbles : 3 gobelets ESTIMÉS (×2,85 = 0,95 × 3) ; Turbo Mines : grille officielle', () {
      expect(defaultRulesFor(sheetForGame('King Thimbles'), 0.95).status, ValueStatus.estimated);
      expect(0.95 * 3, closeTo(2.85, 1e-12));
      expect(defaultRulesFor(sheetForGame('Turbo Mines'), 0.95).status, ValueStatus.official);
      expect(defaultRulesFor(sheetForGame('Mines'), 0.97).status, ValueStatus.hypothesis);
      expect(defaultRulesFor(sheetForGame('Aviator'), 0.97).status, ValueStatus.calculated);
      expect(defaultRulesFor(sheetForGame('Crasher'), 0.97).status, ValueStatus.hypothesis);
    });

    test('Simulation des règles provisoires d\'Apple of Fortune : théorie = expérience', () {
      final rows = defaultRulesFor(sheetForGame('Apple of Fortune'), 0.97).rows;
      final r = runAppleLab(AppleLabParams(rows: rows, stopAt: 4, n: 400000, seed: 5));
      for (final st in r.steps) {
        expect(st.freq, closeTo(st.theory, 0.004));
      }
      expect(r.simulatedRtp, closeTo(r.theoryRtp, 0.01));
    });
  });

  group('Lecture Firestore et membres', () {
    test('Grille saisie avant la v3.2 : OFFICIELLE ; grille absente : règles par défaut', () {
      final saved = CasinoGameSettings.fromJson(const {
        'engine': 'apple',
        'rows': [
          {'cells': 5, 'losing': 1, 'multiplier': 1.21},
        ],
      }, 'Apple of Fortune');
      expect(saved.rows.length, 1);
      expect(saved.rulesStatus, ValueStatus.official);
      expect(saved.availableToMembers, isTrue);
      final empty = CasinoGameSettings.fromJson(const {'engine': 'apple', 'rows': []}, 'Apple of Fortune');
      expect(empty.rows.length, 10);
      expect(empty.rulesStatus, ValueStatus.estimated);
      expect(empty.availableToMembers, isTrue, reason: 'proposé par défaut');
      final blocked = CasinoGameSettings.fromJson(
        const {'engine': 'apple', 'rows': [], 'hypothesesForMembers': false},
        'Towers',
      );
      expect(blocked.rulesStatus, ValueStatus.hypothesis);
      expect(blocked.availableToMembers, isFalse);
      final estimated = CasinoGameSettings.fromJson(
        const {'engine': 'apple', 'rows': [], 'hypothesesForMembers': false},
        'Apple of Fortune',
      );
      expect(estimated.availableToMembers, isTrue, reason: 'ESTIMÉE : pas une simple hypothèse');
    });

    test('Statut enregistré respecté ; Crash, Dice et Mines restent proposés aux membres', () {
      final s = CasinoGameSettings.fromJson(const {
        'engine': 'odds',
        'oddsKind': 'colors',
        'colors': [
          {'name': 'Rouge', 'slots': 7, 'multiplier': 2},
        ],
        'rulesStatus': 'hypothesis',
      }, 'Double');
      expect(s.rulesStatus, ValueStatus.hypothesis);
      for (final g in ['Aviator', 'Crasher', 'Dice', 'Coinflip', 'Mines']) {
        expect(CasinoGameSettings.defaults(g).availableToMembers, isTrue, reason: g);
      }
      final roundTrip = CasinoGameSettings.fromJson(s.toJson(), 'Double');
      expect(roundTrip.rulesStatus, ValueStatus.hypothesis);
    });

    test('Historique : seules les valeurs modifiées sont enregistrées', () {
      final a = CasinoGameSettings.defaults('Aviator');
      final b = CasinoGameSettings.fromJson({...a.toJson(), 'rtp': 0.96, 'rtpOrigin': 'admin'}, 'Aviator');
      final d = settingsDiff(a, b);
      expect(d.keys.toSet(), {'rtp', 'rtpOrigin'});
      expect((d['rtp'] as Map)['from'], 0.97);
      expect((d['rtp'] as Map)['to'], 0.96);
      expect(settingsDiff(a, a), isEmpty);
    });
  });

  group('Validation des paramètres', () {
    final sheet = sheetForGame('Apple of Fortune');

    test('Grille favorable au joueur et multiplicateurs décroissants détectés', () {
      final s = CasinoGameSettings.fromJson(const {
        'engine': 'apple',
        'rows': [
          {'cells': 5, 'losing': 1, 'multiplier': 1.5},
          {'cells': 5, 'losing': 1, 'multiplier': 1.2},
        ],
      }, 'Apple of Fortune');
      final w = validateSettings(s, sheet).where((i) => i.level == IssueLevel.warning).map((i) => i.message);
      expect(w.any((m) => m.contains('> 100 %')), isTrue);
      expect(w.any((m) => m.contains('inférieur')), isTrue);
    });

    test('Pari à RTP > 100 % signalé ; cibles au-delà du maximum signalées', () {
      final odds = CasinoGameSettings.fromJson(const {
        'engine': 'odds',
        'oddsKind': 'custom',
        'customBets': [
          {'label': 'Tir', 'probability': 0.6, 'multiplier': 2},
        ],
      }, 'Penalty');
      expect(validateSettings(odds, sheetForGame('Penalty')).any((i) => i.level == IssueLevel.warning), isTrue);
      final crash = CasinoGameSettings.fromJson(const {'engine': 'crash', 'maxMultiplier': 10}, 'Aviator');
      expect(
        validateSettings(crash, sheetForGame('Aviator')).any((i) => i.message.contains('dépassent')),
        isTrue,
      );
    });

    test('Paramètres officiels cohérents : aucune erreur ni avertissement', () {
      final s = CasinoGameSettings.fromJson(const {
        'engine': 'crash',
        'rtp': 0.96,
        'rtpOrigin': 'admin',
        'maxMultiplier': 999999,
      }, 'Crash X');
      expect(validateSettings(s, sheetForGame('Crash X')).where((i) => i.level != IssueLevel.info), isEmpty);
    });
  });

  group('RTP ESTIMÉ (Crash)', () {
    test('100 000 parties à 96 % : estimation à ±0,5 point', () {
      final rnd = math.Random(8);
      final xs = [
        for (var i = 0; i < 100000; i++) math.max(1.0, (96 / (1 - rnd.nextDouble())).floorToDouble() / 100),
      ];
      final e = estimateCrashRtp(xs)!;
      expect(e.n, 100000);
      expect(e.rtp, closeTo(0.96, 0.005)); // ±3,3 écarts-types
    });

    test('Intervalle à 95 % : couverture réelle mesurée sur 200 répétitions', () {
      final rnd = math.Random(12);
      var covered = 0;
      for (var rep = 0; rep < 200; rep++) {
        final xs = [
          for (var i = 0; i < 5000; i++) math.max(1.0, (96 / (1 - rnd.nextDouble())).floorToDouble() / 100),
        ];
        final e = estimateCrashRtp(xs)!;
        if (e.low <= 0.96 && 0.96 <= e.high) covered++;
      }
      expect(covered / 200, greaterThan(0.9));
    });

    test('Trop peu de parties ou valeurs invalides : pas d\'estimation', () {
      expect(estimateCrashRtp(List.filled(150, 2.0)), isNull);
      expect(estimateCrashRtp([...List.filled(150, 2.0), ...List.filled(100, double.nan)]), isNull);
    });
  });

  group('Modèles Provably Fair génériques', () {
    test('Extraction de U sur 52 bits', () {
      expect(uniformFromHex('0000000000000abc'), 0);
      expect(uniformFromHex('8000000000000'), 0.5);
      expect(uniformFromHex('fffffffffffff'), lessThan(1));
      expect(uniformFromHex('xyz').isNaN, isTrue);
      expect(uniformFromHex('12').isNaN, isTrue);
    });

    test('M = ⌊100·RTP/(1−U)⌋/100 : U = 0,5 donne ×1,94 à 97 % ; U = 0 donne ×1 (plancher)', () {
      expect(crashFromUniform(0.5, 0.97), 1.94);
      expect(crashFromUniform(0, 0.97), 1);
      expect(crashFromUniform(1, 0.97).isNaN, isTrue);
      expect(crashFromUniform(0.5, 1.2).isNaN, isTrue);
    });

    test('La forme générique respecte P(M ≥ x) = RTP / x (1 000 000 de tirages)', () {
      final rnd = math.Random(31);
      var k2 = 0, k10 = 0;
      const n = 1000000;
      for (var i = 0; i < n; i++) {
        final m = crashFromUniform(rnd.nextDouble(), 0.97);
        if (m >= 2) k2++;
        if (m >= 10) k10++;
      }
      expect(k2 / n, closeTo(0.485, 0.002));
      expect(k10 / n, closeTo(0.097, 0.001));
    });

    test('Comparaison au multiplicateur affiché, résultats reproductibles', () {
      final a = crashModels(serverSeed: 'graine-test', clientSeeds: ['c1', 'c2', 'c3'], rtp: 0.97);
      expect(a.length, 3); // B, C, D (pas d'empreinte combinée fournie)
      final d = a.last;
      final again = crashModels(
        serverSeed: 'graine-test',
        clientSeeds: ['c1', 'c2', 'c3'],
        rtp: 0.97,
        shownMultiplier: d.multiplier,
      );
      expect(again.last.matches, isTrue);
      expect(again.last.hashUsed, sha256Hex('graine-test'));
      expect(crashModels(serverSeed: '  ', rtp: 0.97), isEmpty);
      final withCombined = crashModels(serverSeed: 's', combinedHash: 'f' * 128, rtp: 0.97);
      expect(withCombined.first.name, startsWith('A'));
    });
  });
}
