// Tests v3 : moteurs à tirage unique, catalogue des jeux, réglages par défaut,
// absence de fuite de données, validation croisée, dérive, simulations
// (≥ 1 000 000, graine reproductible) et affichage des nouveaux écrans.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/crash_engine.dart';
import 'package:noxe/casino_math/game_catalog.dart';
import 'package:noxe/casino_math/mines_engine.dart';
import 'package:noxe/casino_math/odds_engine.dart';
import 'package:noxe/casino_math/simulation_lab.dart';
import 'package:noxe/casino_math/stats.dart';
import 'package:noxe/casino_math/value_status.dart';
import 'package:noxe/screens/admin_casino_dashboard_screen.dart';
import 'package:noxe/screens/casino_screen.dart';
import 'package:noxe/services/casino_data_repository.dart';
import 'package:noxe/services/casino_repository.dart';
import 'package:noxe/theme/app_theme.dart';
import 'package:noxe/widgets/casino_analysis_view.dart';
import 'package:noxe/widgets/casino_sheet_view.dart';

/// Loi théorique du Crash : M = ⌊100·r/U⌋/100, au moins 1.
List<double> _crashRounds(int n, int seed, {double rtp = 0.97, double factor = 1}) {
  final rnd = math.Random(seed);
  return [
    for (var i = 0; i < n; i++) math.max(1.0, (100 * rtp / (1 - rnd.nextDouble())).floor() / 100 * factor),
  ];
}

void main() {
  group('Moteur Dice / Coinflip / Thimbles / Double', () {
    test('Dice : p = T/100, m = RTP/p, RTP implicite = RTP', () {
      final bets = oddsBets(const OddsConfig(kind: OddsKind.dice, rtp: 0.97));
      expect(bets.length, diceThresholds.length);
      for (final b in bets) {
        expect(b.valid, isTrue);
        expect(b.impliedRtp, closeTo(0.97, 1e-12));
        expect(b.expectedValue, closeTo(-0.03, 1e-12));
      }
      final half = bets.firstWhere((b) => b.label == 'Sous 50');
      expect(half.probability, 0.5);
      expect(half.multiplier, closeTo(1.94, 1e-12));
      expect(half.sd, closeTo(1.94 * 0.5, 1e-12));
    });

    test('Coinflip : série de k lancers, p = 0,5^k', () {
      final bets = oddsBets(const OddsConfig(kind: OddsKind.coinflip, rtp: 0.97, maxStreak: 4));
      expect(bets.length, 4);
      expect(bets[2].probability, 0.125);
      expect(bets[2].multiplier, closeTo(7.76, 1e-12));
    });

    test('Thimbles : p = 1/n, m = RTP·n', () {
      final b = oddsBets(const OddsConfig(kind: OddsKind.thimbles, rtp: 0.97, cups: 3)).single;
      expect(b.probability, closeTo(1 / 3, 1e-12));
      expect(b.multiplier, closeTo(2.91, 1e-12));
      expect(oddsBets(const OddsConfig(kind: OddsKind.thimbles, cups: 1)), isEmpty);
    });

    test('Double : la roue saisie donne p = cases/total, RTP calculé et non supposé', () {
      final colors = parseColors('Rouge 7 2\nNoir 7 2\n\nVert 1 14x')!;
      expect(colors.length, 3);
      final c = OddsConfig(kind: OddsKind.colors, colors: colors);
      final bets = oddsBets(c);
      expect(bets.first.probability, closeTo(7 / 15, 1e-12));
      expect(bets.last.impliedRtp, closeTo(14 / 15, 1e-12));
      final range = wheelRtpRange(c)!;
      expect(range.min, closeTo(14 / 15, 1e-12));
      expect(range.max, closeTo(14 / 15, 1e-12));
      expect(ColorSlot.fromJson(colors.first.toJson()).slots, 7);
    });

    test('Entrées invalides : aucune division par zéro, aucun pari', () {
      expect(parseColors('Rouge 7'), isNull);
      expect(parseColors('Rouge 0 2'), isNull);
      expect(parseColors('Rouge 7 0,5'), isNull);
      expect(parseColors('Rouge sept 2'), isNull);
      expect(parseColors(''), isEmpty);
      expect(oddsBets(const OddsConfig(kind: OddsKind.colors)), isEmpty);
      expect(oddsBets(const OddsConfig(kind: OddsKind.dice, rtp: 0)), isEmpty);
      expect(oddsBets(const OddsConfig(kind: OddsKind.dice, rtp: 1)), isEmpty);
      expect(oddsBets(const OddsConfig(kind: OddsKind.coinflip, rtp: double.nan)), isEmpty);
      expect(wheelRtpRange(const OddsConfig(kind: OddsKind.dice)), isNull);
      expect(const OddsBet('x', 0, 2).valid, isFalse);
      expect(const OddsBet('x', 0.5, double.infinity).valid, isFalse);
    });

    test('Paris personnalisés : saisie, RTP calculé par pari, entrées invalides', () {
      final bets = parseCustomBets('Tir gauche 40 2,4\nTir centre 25% x3.8')!;
      expect(bets.length, 2);
      expect(bets.first.label, 'Tir gauche');
      expect(bets.first.impliedRtp, closeTo(0.96, 1e-12));
      final c = OddsConfig(kind: OddsKind.custom, customBets: bets);
      expect(c.ready, isTrue);
      expect(oddsBets(c), bets);
      expect(wheelRtpRange(c)!.max, closeTo(0.96, 1e-12));
      expect(OddsBet.fromJson(bets.last.toJson()).multiplier, 3.8);
      expect(parseCustomBets('Tir 40'), isNull);
      expect(parseCustomBets('Tir 0 2'), isNull);
      expect(parseCustomBets('Tir 100 2'), isNull);
      expect(parseCustomBets('Tir 40 0,5'), isNull);
      expect(parseCustomBets('40 2'), isNull);
      expect(const OddsConfig(kind: OddsKind.custom).ready, isFalse);
    });

    test('Hypothèse « même RTP par pari » : p = RTP / m, jamais au-delà de 1', () {
      final b = betsAssumingConstantRtp(0.9614, const [2, 15, 1, 0.5]);
      expect(b.length, 2);
      expect(b.first.probability, closeTo(0.4807, 1e-12));
      for (final x in b) {
        expect(x.impliedRtp, closeTo(0.9614, 1e-12));
      }
      expect(betsAssumingConstantRtp(1.2, const [2]), isEmpty);
    });

    test('Cote prudente : plus haut multiplicateur parmi les paris à p ≥ 0,8', () {
      final dice = oddsCoteBet(oddsBets(const OddsConfig(kind: OddsKind.dice)))!;
      expect(dice.label, 'Sous 80');
      final thimbles = oddsCoteBet(oddsBets(const OddsConfig(kind: OddsKind.thimbles)))!;
      expect(thimbles.probability, closeTo(1 / 3, 1e-12));
      expect(oddsCoteBet(const []), isNull);
    });
  });

  group('Catalogue des jeux', () {
    test('Toute valeur vérifiée a une source, une date et un ordre de grandeur plausible', () {
      for (final e in gameCatalog.entries) {
        final s = e.value;
        expect(s.slug, e.key);
        if (s.rtp != null) {
          expect(s.rtp! > 0 && s.rtp! < 1, isTrue, reason: s.name);
          expect(s.source, isNotNull, reason: s.name);
          expect(s.checkedOn, isNotNull, reason: s.name);
          expect(s.rtpVerified, isTrue);
          expect(s.houseEdge, closeTo(1 - s.rtp!, 1e-12));
        } else {
          expect(s.rtpVerified, isFalse);
          expect(s.unverified, isNotEmpty, reason: s.name);
        }
        if (s.maxMultiplier != null) expect(s.source, isNotNull, reason: s.name);
      }
    });

    test('Valeurs officielles relevées le 24/12/2026', () {
      expect(gameCatalog['spaceman']!.rtp, 0.95);
      expect(gameCatalog['crashx']!.rtp, 0.96);
      expect(gameCatalog['crashx']!.maxMultiplier, 999999);
      expect(gameCatalog['towers']!.maxMultiplier, 3840.21);
      expect(gameCatalog['turbomines']!.officialGridSides, [3, 5, 7, 9]);
    });

    test('Penalty Duel : RTP et maximum officiels BGaming, probabilités non publiées', () {
      final s = sheetForGame('Penalty Duel');
      expect(s.rtp, 0.9614);
      expect(s.maxMultiplier, 4860);
      expect(s.source, contains('bgaming.com'));
      expect(s.officialMultipliers, [2, 3, 4, 6, 8, 9, 12, 15]);
      expect(s.unverified, contains('Probabilité de chaque pari'));
      final d = CasinoGameSettings.defaults('Penalty Duel');
      expect(d.engine, CasinoEngine.odds);
      expect(d.oddsKind, OddsKind.custom);
      expect(d.rtpOrigin, RtpOrigin.publisher);
      expect(d.rulesReady, isTrue);
      expect(d.rulesStatus, ValueStatus.hypothesis, reason: 'probabilités supposées, jamais présentées comme officielles');
      expect(d.availableToMembers, isTrue, reason: 'hypothèses proposées aux membres par défaut');
    });

    test('Aviator : RTP non vérifié auprès de l\'éditeur, jamais inventé', () {
      final a = sheetForGame('Aviator');
      expect(a.rtp, isNull);
      expect(a.rtpVerified, isFalse);
    });

    test('Jeu inconnu : aucune mécanique supposée', () {
      final s = sheetForGame('Jeu Imaginaire 3000');
      expect(s.mechanic, GameMechanic.none);
      expect(s.rtp, isNull);
      expect(defaultEngineFor('Jeu Imaginaire 3000'), CasinoEngine.none);
    });
  });

  group('Réglages par défaut et lecture Firestore', () {
    test('Spaceman : RTP éditeur 95 %, Aviator : hypothèse 97 % signalée', () {
      final s = CasinoGameSettings.defaults('Spaceman');
      expect(s.engine, CasinoEngine.crash);
      expect(s.rtp, 0.95);
      expect(s.rtpOrigin, RtpOrigin.publisher);
      final a = CasinoGameSettings.defaults('Aviator');
      expect(a.rtp, 0.97);
      expect(a.rtpOrigin, RtpOrigin.estimated, reason: 'sites tiers, pas l\'éditeur');
      final unknown = CasinoGameSettings.defaults('Crash 1917');
      expect(unknown.rtp, assumedRtp);
      expect(unknown.rtpOrigin, RtpOrigin.assumption);
      expect(a.configured, isFalse);
    });

    test('Mines et jeux à tirage unique actifs par défaut', () {
      expect(CasinoGameSettings.defaults('Mines').engine, CasinoEngine.mines);
      expect(CasinoGameSettings.defaults('Mines').rulesReady, isTrue);
      final dice = CasinoGameSettings.defaults('Dice');
      expect(dice.engine, CasinoEngine.odds);
      expect(dice.oddsKind, OddsKind.dice);
      expect(CasinoGameSettings.defaults('Coinflip').oddsKind, OddsKind.coinflip);
      final thimbles = CasinoGameSettings.defaults('Thimbles');
      expect(thimbles.oddsKind, OddsKind.custom);
      expect(thimbles.customBets.map((b) => b.multiplier), [1.44, 2.88]);
      expect(CasinoGameSettings.defaults('King Thimbles').oddsKind, OddsKind.thimbles);
      final dbl = CasinoGameSettings.defaults('Double');
      expect(dbl.oddsKind, OddsKind.colors);
      expect(dbl.rulesReady, isTrue, reason: 'roue provisoire');
      expect(dbl.rulesStatus, ValueStatus.hypothesis);
      expect(dbl.availableToMembers, isTrue);
      final apple = CasinoGameSettings.defaults('Apple of Fortune');
      expect(apple.rulesReady, isTrue);
      expect(apple.rulesStatus, ValueStatus.estimated);
      expect(apple.availableToMembers, isTrue);
    });

    test('Document nul, vide ou invalide : valeurs sûres', () {
      expect(CasinoGameSettings.fromJson(null, 'Aviator').rtp, assumedRtp);
      final empty = CasinoGameSettings.fromJson(const {}, 'Aviator');
      expect(empty.configured, isFalse);
      expect(empty.engine, CasinoEngine.crash);
      final bad = CasinoGameSettings.fromJson(const {'engine': 'inconnu', 'rtp': 5, 'targets': ['a', -1, 0.5]}, 'Dice');
      expect(bad.engine, CasinoEngine.odds);
      expect(bad.rtp, lessThan(1));
      expect(bad.rtpOrigin, RtpOrigin.admin);
      expect(bad.targets, defaultCrashTargets);
    });

    test('Aller-retour JSON', () {
      final s = CasinoGameSettings.fromJson(const {
        'engine': 'odds',
        'rtp': 0.96,
        'rtpOrigin': 'admin',
        'oddsKind': 'colors',
        'customBets': [
          {'label': 'Tir', 'probability': 0.4, 'multiplier': 2.4},
          {'label': 'Faux', 'probability': 2, 'multiplier': 2},
        ],
        'colors': [
          {'name': 'Rouge', 'slots': 7, 'multiplier': 2},
          {'name': 'Vert', 'slots': 1, 'multiplier': 14},
        ],
      }, 'Double');
      final back = CasinoGameSettings.fromJson(s.toJson(), 'Double');
      expect(back.configured, isTrue);
      expect(back.oddsKind, OddsKind.colors);
      expect(back.colors.length, 2);
      expect(back.rulesReady, isTrue);
      expect(back.rtp, 0.96);
      expect(back.customBets.length, 1, reason: 'le pari invalide est écarté');
    });
  });

  group('Prédiction : fuite de données, validation croisée, dérive', () {
    test('Les caractéristiques de la partie t ignorent les parties t, t+1…', () {
      final xs = _crashRounds(400, 1);
      final changed = [...xs.sublist(0, 200), for (var i = 200; i < 400; i++) 1000.0];
      for (final t in [20, 100, 200]) {
        expect(crashFeatureRow(changed, t, 2), crashFeatureRow(xs, t, 2));
      }
    });

    test('Jeu indépendant : aucun avantage prédictif démontré', () {
      final a = analyzeCrash(_crashRounds(3000, 7), const CrashConfig());
      expect(a.crossValidation, isNotNull);
      expect(a.predictiveEdge, isFalse);
      expect(a.algorithm, startsWith('Loi théorique'));
      expect(a.distributionStable, isTrue);
    });

    test('Suite dépendante (contrôle) : le modèle la détecte et la validation croisée est stable', () {
      final rnd = math.Random(3);
      var hit = false;
      final xs = <double>[];
      for (var i = 0; i < 3000; i++) {
        hit = rnd.nextDouble() < (hit ? 0.85 : 0.15);
        xs.add(hit ? 2 + rnd.nextDouble() : 1 + rnd.nextDouble() * 0.9);
      }
      final a = analyzeCrash(xs, const CrashConfig());
      expect(a.crossValidation!.consistent, isTrue);
      expect(a.predictiveEdge, isTrue);
    });

    test('Test KS : même loi acceptée, loi décalée détectée', () {
      final same = ksTwoSample(_crashRounds(2000, 1), _crashRounds(2000, 2));
      expect(same.p, greaterThan(0.01));
      final shifted = ksTwoSample(_crashRounds(2000, 1), _crashRounds(2000, 2, factor: 3));
      expect(shifted.p, lessThan(1e-6));
      final drift = analyzeCrash([..._crashRounds(1000, 5), ..._crashRounds(1000, 6, factor: 3)], const CrashConfig());
      expect(drift.distributionStable, isFalse);
    });

    test('Moins de 100 parties : pas de test de dérive', () {
      final a = analyzeCrash(_crashRounds(50, 1), const CrashConfig());
      expect(a.drift, isNull);
      expect(a.crossValidation, isNull);
    });
  });

  group('Simulations (≥ 1 000 000, graine reproductible)', () {
    test('Dice « sous 50 » : 1 000 000 de parties, RTP simulé = 97 %', () {
      final r = runOddsLab(const OddsLabParams(probability: 0.5, multiplier: 1.94, n: 1000000, seed: 11));
      expect(r.n, 1000000);
      expect(r.theoryRtp, closeTo(0.97, 1e-12));
      expect(r.simulatedRtp, closeTo(0.97, 0.005));
      expect(r.steps.single.freq, closeTo(0.5, 0.003));
      expect(r.elapsedMs, lessThan(5000));
    });

    test('Thimbles : 1 000 000 de parties', () {
      final r = runOddsLab(const OddsLabParams(probability: 1 / 3, multiplier: 2.91, n: 1000000, seed: 12));
      expect(r.simulatedRtp, closeTo(0.97, 0.007));
    });

    test('Mines 3 mines, 5 cases : 1 000 000 de parties', () {
      const c = MinesConfig();
      final r = runMinesLab(const MinesLabParams(config: c, picks: 5, n: 1000000, seed: 13));
      expect(r.steps.last.freq, closeTo(c.survival(5), 0.003));
      expect(r.simulatedRtp, closeTo(0.97, 0.01));
    });

    test('Même graine : mêmes résultats ; autre graine : résultats différents', () {
      const p = OddsLabParams(probability: 0.25, multiplier: 3.88, n: 50000, seed: 99);
      final a = runOddsLab(p), b = runOddsLab(p);
      expect(a.meanReturn, b.meanReturn);
      final c = runOddsLab(const OddsLabParams(probability: 0.25, multiplier: 3.88, n: 50000, seed: 100));
      expect(c.meanReturn, isNot(a.meanReturn));
    });

    test('Mines : probabilité conditionnelle et cohérence des multiplicateurs', () {
      const c = MinesConfig(cells: 25, mines: 3, rtp: 0.97);
      for (var k = 1; k <= c.maxPicks; k++) {
        expect(c.multiplier(k) * c.survival(k), closeTo(0.97, 1e-9));
        expect(c.multiplier(k), greaterThan(c.multiplier(k - 1)));
        final risk = 1 - c.survival(k) / c.survival(k - 1);
        expect(risk, closeTo(3 / (25 - k + 1), 1e-12));
      }
      expect(const MinesConfig(cells: 25, mines: 25).valid, isFalse);
      expect(const MinesConfig(cells: 25, mines: 0).valid, isFalse);
    });
  });

  group('Tableau de bord (logique)', () {
    final bookmakers = [
      CasinoBookmaker(name: '1xBet', games: [
        CasinoGame(name: 'Aviator'),
        CasinoGame(name: 'Spaceman'),
        CasinoGame(name: 'Mines'),
        CasinoGame(name: 'Double'),
        CasinoGame(name: 'Penalty'),
      ]),
    ];
    final entries = buildDashboard(bookmakers, {
      casinoGameKey('1xBet', 'Aviator'): {'engine': 'crash', 'rtp': 0.97},
    });

    test('États de configuration', () {
      String state(String n) => entries.firstWhere((e) => e.game.name == n).configState;
      expect(state('Aviator'), 'Configuré');
      expect(state('Spaceman'), 'Valeurs par défaut');
      expect(state('Double'), 'Règles : HYPOTHÈSE');
      expect(state('Penalty'), 'Règles : HYPOTHÈSE');
    });

    test('Filtres et recherche', () {
      int count(DashboardFilter f, [String q = '']) => entries.where((e) => matchesFilter(e, f, q)).length;
      expect(count(DashboardFilter.all), 5);
      expect(count(DashboardFilter.crash), 2);
      expect(count(DashboardFilter.mines), 1);
      expect(count(DashboardFilter.odds), 2);
      expect(count(DashboardFilter.none), 0);
      expect(count(DashboardFilter.all, 'SPACE'), 1);
      expect(count(DashboardFilter.all, '1xbet'), 5);
      expect(count(DashboardFilter.unverified), 3, reason: 'Mines, Double, Penalty');
    });
  });

  group('Affichage', () {
    Future<void> pump(WidgetTester tester, Widget child, Size size, double scale, {bool scroll = true}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: scroll ? SingleChildScrollView(padding: const EdgeInsets.all(16), child: child) : child,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final dashboard = buildDashboard([
      CasinoBookmaker(name: '1xBet', games: [CasinoGame(name: 'Spaceman'), CasinoGame(name: 'Double')]),
    ], const {});

    for (final size in const [Size(320, 640), Size(411, 891), Size(800, 1280)]) {
      for (final scale in const [1.0, 1.6]) {
        final label = '${size.width.toInt()} px, police ×$scale';

        for (final game in const ['Mines', 'Dice', 'Coinflip', 'Double', 'Penalty', 'Penalty Duel']) {
          testWidgets('Fiche $game sans débordement - $label', (tester) async {
            await pump(
              tester,
              GameSheetView(
                gameKey: casinoGameKey('1xBet', game),
                gameName: game,
                bookmaker: '1xBet',
                settings: CasinoGameSettings.defaults(game),
              ),
              size,
              scale,
              scroll: false,
            );
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('Résultats Dice et Double sans débordement - $label', (tester) async {
          await pump(
            tester,
            Column(children: [
              const OddsResultView(config: OddsConfig(kind: OddsKind.dice)),
              OddsResultView(config: OddsConfig(kind: OddsKind.colors, colors: parseColors('Rouge 7 2\nNoir 7 2\nVert 1 14')!)),
              OddsResultView(config: OddsConfig(kind: OddsKind.custom, customBets: betsAssumingConstantRtp(0.9614, const [2, 3, 4, 6, 8, 9, 12, 15]))),
              const CoteCard(cote: '×1,21', detail: 'Sous 80'),
            ]),
            size,
            scale,
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Message code promo N23 sans débordement - $label', (tester) async {
          await pump(
            tester,
            Column(children: [
              const N23CodeNotice(),
              N23CodeNotice(bookmaker: CasinoBookmaker(name: '1xBet', promoCode: 'N23')),
              N23CodeNotice(bookmaker: CasinoBookmaker(name: 'Megapari')),
            ]),
            size,
            scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.textContaining('code promo', findRichText: true), findsNWidgets(3));
        });

        testWidgets('Lignes du tableau de bord sans débordement - $label', (tester) async {
          await pump(tester, Column(children: [for (final e in dashboard) DashboardTile(entry: e)]), size, scale);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Spaceman'), findsWidgets);
        });
      }
    }
  });
}
