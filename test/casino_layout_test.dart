// Les résultats d'analyse du Casino s'affichent sans débordement sur petit
// téléphone, grand téléphone et tablette, avec une police normale et agrandie.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/apple_engine.dart';
import 'package:noxe/casino_math/crash_engine.dart';
import 'package:noxe/casino_math/mines_engine.dart';
import 'package:noxe/casino_math/simulation_lab.dart';
import 'package:noxe/theme/app_theme.dart';
import 'package:noxe/services/casino_data_repository.dart';
import 'package:noxe/widgets/casino_analysis_view.dart';
import 'package:noxe/widgets/casino_lab_view.dart';

Future<void> _pump(WidgetTester tester, Widget child, Size size, double scale) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final rnd = math.Random(4);
  final rounds = [for (var i = 0; i < 600; i++) math.max(1.0, 0.97 / (1 - rnd.nextDouble()))];
  final crash = analyzeCrash(rounds, const CrashConfig());
  const rows = [
    AppleRow(cells: 5, losing: 1, multiplier: 1.21),
    AppleRow(cells: 5, losing: 2, multiplier: 2.02),
    AppleRow(cells: 4, losing: 3, multiplier: 7.76),
  ];
  final apple = analyzeApple(rows, [
    for (var i = 0; i < 60; i++) AppleObservation(1, [rnd.nextInt(5) + 1]),
  ]);
  final at = DateTime(2026, 12, 24, 18, 5);
  final crashLab = runCrashLab(const CrashLabParams(rtp: 0.97, targets: [1.2, 1.5, 2, 3, 5, 10], n: 20000));
  final minesLab = runMinesLab(const MinesLabParams(config: MinesConfig(), picks: 5, n: 20000));

  for (final size in const [Size(320, 640), Size(411, 891), Size(800, 1280)]) {
    for (final scale in const [1.0, 1.6]) {
      final label = '${size.width.toInt()} px, police ×$scale';

      testWidgets('Résultats Crash sans débordement - $label', (tester) async {
        await _pump(tester, CrashResultView(analysis: crash, at: at), size, scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Prochaine partie'), findsOneWidget);
      });

      testWidgets('Résultats Apple of Fortune sans débordement - $label', (tester) async {
        await _pump(tester, AppleResultView(analysis: apple, at: at), size, scale);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('même risque'), findsOneWidget);
      });

      testWidgets('Résultats du laboratoire Crash sans débordement - $label', (tester) async {
        await _pump(tester, CrashLabResultView(crashLab), size, scale);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('parties simulées'), findsOneWidget);
      });

      testWidgets('Résultats du laboratoire Mines sans débordement - $label', (tester) async {
        await _pump(tester, StepLabResultView(minesLab, apple: false), size, scale);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Cote Mines avec réglage sans débordement - $label', (tester) async {
        await _pump(tester, const CoteCard(cote: '×1,10', detail: '3 mines • 1 case'), size, scale);
        expect(tester.takeException(), isNull);
      });

      for (final engine in const [CasinoEngine.crash, CasinoEngine.mines, CasinoEngine.apple]) {
        testWidgets('Laboratoire ${engine.name} sans débordement - $label', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          final settings = CasinoGameSettings(engine: engine, rows: engine == CasinoEngine.apple ? rows : const []);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: MediaQuery(
                data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: CasinoLabView(gameKey: 'test_${engine.name}', settings: settings),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView).first, const Offset(0, -4000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
