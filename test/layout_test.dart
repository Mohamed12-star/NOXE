import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/models/challenge_model.dart';
import 'package:noxe/models/match_model.dart';
import 'package:noxe/theme/app_theme.dart';
import 'package:noxe/widgets/challenge_day_card.dart';
import 'package:noxe/widgets/challenge_overview_card.dart';
import 'package:noxe/widgets/main_bottom_nav.dart';
import 'package:noxe/widgets/menu_category_card.dart';
import 'package:noxe/widgets/match_prediction_card.dart';

MatchModel _match(MatchResultStatus status) => MatchModel(
      id: 'm1',
      leagueName: 'UEFA Champions League - Phase de groupes - Journée 4',
      flagEmoji: '🏆',
      time: '20:45',
      status: status,
      homeTeam: const TeamModel(
          name: 'Paris Saint-Germain Football Club', initials: 'PSG', logoColor: Colors.blue),
      awayTeam: const TeamModel(
          name: 'Association Sportive de Monaco', initials: 'ASM', logoColor: Colors.red),
      prediction: const PredictionModel(
          labelKey: 'Les deux équipes marquent et plus de 2,5 buts', odds: 1.85),
      resultText: 'Victoire de Paris Saint-Germain 3-1 après prolongation',
    );

Future<void> _pump(WidgetTester tester, Widget child, Size size, double textScale) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
}

void main() {
  _textsNotCut();
  const sizes = [Size(320, 568), Size(360, 640), Size(411, 891), Size(800, 1280)];
  const scales = [1.0, 1.6];

  for (final size in sizes) {
    for (final scale in scales) {
      final label = '${size.width.toInt()}x${size.height.toInt()} police x$scale';

      testWidgets('Carte de pronostic sans débordement - $label', (tester) async {
        await _pump(
          tester,
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              MatchPredictionCard(match: _match(MatchResultStatus.win)),
              MatchPredictionCard(match: _match(MatchResultStatus.pending)),
            ]),
          ),
          size,
          scale,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('Cartes du Défi Montant sans débordement - $label', (tester) async {
        await _pump(
          tester,
          Padding(
            padding: const EdgeInsets.all(16),
            child: GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 160,
              ),
              children: [
                for (final s in ChallengeDayStatus.values)
                  ChallengeDayCard(day: ChallengeDayModel(dayNumber: 1, odds: 1.96, status: s)),
              ],
            ),
          ),
          size,
          scale,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('Résumé du Défi Montant et catégories sans débordement - $label', (tester) async {
        final challenge = ChallengeModel(
          minStakeFcfa: 1000000,
          dailyOdds: 1.9,
          finalGoalFcfa: 400000000,
          durationDays: 7,
          days: [
            for (var d = 1; d <= 7; d++)
              ChallengeDayModel(dayNumber: d, status: ChallengeDayStatus.pending),
          ],
        );
        await _pump(
          tester,
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              ChallengeOverviewCard(challenge: challenge),
              const SizedBox(height: 12),
              ChallengeProgressCard(challenge: challenge),
              const SizedBox(height: 12),
              const MenuCategoryCard(
                title: 'COTE 50+ VIP - SÉLECTION SPÉCIALE DU WEEK-END',
                icon: Icons.star_rounded,
                iconColor: Colors.orange,
              ),
            ]),
          ),
          size,
          scale,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('Menu du bas sans débordement - $label', (tester) async {
        await _pump(
          tester,
          MainBottomNav(selectedTab: MainTab.codePromo, onTabSelected: (_) {}),
          size,
          scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}

void _textsNotCut() {
  testWidgets('Le texte du pronostic et les noms sont affichés en entier', (tester) async {
    await _pump(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: MatchPredictionCard(match: _match(MatchResultStatus.pending)),
      ),
      const Size(360, 640),
      1.0,
    );
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      expect(text.overflow, isNot(TextOverflow.ellipsis),
          reason: '"${text.data}" ne doit pas être coupé avec « … »');
      expect(text.maxLines, isNull, reason: '"${text.data}" ne doit pas être limité en lignes');
    }
    expect(find.text('Les deux équipes marquent et plus de 2,5 buts'), findsOneWidget);
    expect(find.text('Association Sportive de Monaco'), findsOneWidget);
  });
}
