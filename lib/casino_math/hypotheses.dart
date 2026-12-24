/// Règles provisoires (HYPOTHÈSES) pour les jeux dont l'éditeur ne publie pas
/// toutes les règles. Elles permettent aux moteurs de fonctionner ; elles sont
/// signalées partout comme hypothèses et se remplacent depuis les Réglages.
///
/// Chaque hypothèse est construite ainsi :
/// 1. on garde tout ce qui est officiel (RTP, multiplicateurs publiés…) ;
/// 2. on choisit la structure la plus simple compatible avec les règles
///    connues du jeu ;
/// 3. les multiplicateurs manquants sont CALCULÉS par la formule du RTP
///    constant : M = RTP / P(gagner).
library;

import 'dart:math' as math;

import 'apple_engine.dart';
import 'game_catalog.dart';
import 'odds_engine.dart';
import 'value_status.dart';

class RulesHypothesis {
  final List<AppleRow> rows;
  final List<ColorSlot> colors;
  final List<OddsBet> bets;
  final int cups, cells, mines;

  /// Statut des règles ainsi construites.
  final ValueStatus status;

  /// Ce qui a été supposé, et pourquoi.
  final String justification;

  const RulesHypothesis({
    this.rows = const [],
    this.colors = const [],
    this.bets = const [],
    this.cups = 3,
    this.cells = 25,
    this.mines = 3,
    required this.status,
    required this.justification,
  });
}

/// Multiplicateur « RTP constant » arrondi au centième inférieur, comme les
/// jeux l'affichent : M(k) = ⌊100·RTP / P(k)⌋ / 100.
double constantRtpMultiplier(double rtp, double probability) =>
    probability <= 0 ? 0 : math.max(1.0, (100 * rtp / probability + 1e-9).floorToDouble() / 100);

/// Complète les multiplicateurs manquants (0) d'une grille par la formule du
/// RTP constant ; les multiplicateurs saisis sont conservés.
List<AppleRow> rowsWithCalculatedMultipliers(List<AppleRow> rows, double rtp) {
  var survival = 1.0;
  return [
    for (final r in rows)
      () {
        survival *= r.survival;
        return r.multiplier > 0
            ? r
            : AppleRow(cells: r.cells, losing: r.losing, multiplier: constantRtpMultiplier(rtp, survival));
      }(),
  ];
}

/// Roue de Double à 15 cases (7 rouges ×2, 7 noires ×2, 1 verte ×14) :
/// structure classique des jeux « Double ». HYPOTHÈSE.
const doubleWheelHypothesis = [ColorSlot('Rouge', 7, 2), ColorSlot('Noir', 7, 2), ColorSlot('Vert', 1, 14)];

/// Tirs successifs : 1 chance sur 2 par tir, k tirs de suite (k ≤ 5).
List<OddsBet> successiveShotsHypothesis(double rtp, {double perShot = 0.5, int shots = 5}) => [
  for (var k = 1; k <= shots; k++)
    OddsBet(
      k == 1 ? '1 but' : '$k buts de suite',
      math.pow(perShot, k).toDouble(),
      constantRtpMultiplier(rtp, math.pow(perShot, k).toDouble()),
    ),
];

/// Apple of Fortune (1xGames) : échelle des multiplicateurs publiée par des
/// sites tiers (slotcatalog.com, vérifié le 24/12/2026), de la rangée 1 à 10.
const appleOfFortuneMultipliers = [1.23, 1.54, 1.93, 2.41, 4.02, 6.71, 11.18, 27.97, 69.93, 349.68];

/// Pommes pourries par rangée (sur 5), DÉDUITES de l'échelle : le rapport entre
/// deux rangées vaut 5 / (5 − pourries), soit ×1,25 (1), ×1,667 (2), ×2,5 (3)
/// et ×5 (4). Avec un RTP de 99 %, M = ⌊100·0,99 / P⌋ / 100 redonne les dix
/// multiplicateurs au centième près.
const appleOfFortuneLosing = [1, 1, 1, 1, 2, 2, 2, 3, 3, 4];

const appleOfFortuneJustification =
    'ESTIMÉE : multiplicateurs ×1,23 → ×349,68 publiés par des sites tiers (slotcatalog.com), pas par 1xGames. '
    'Pommes pourries par rangée CALCULÉES à partir des multiplicateurs : 1, 1, 1, 1, 2, 2, 2, 3, 3, 4 sur 5. '
    'Avec un RTP de 99 %, la formule M = RTP / P(atteindre la rangée) redonne exactement les dix multiplicateurs. '
    'À vérifier dans le jeu.';

const penaltyJustification =
    'ESTIMÉE : échelle ×1,92, ×3,84, ×7,68, ×15,36, ×30,72 (5 tirs) donnée de façon concordante par plusieurs '
    'sites tiers, pas par 1win Games. Chaque palier double : 1 chance sur 2 par tir, soit un RTP CALCULÉ de 96 % '
    '(0,5 × 1,92). À vérifier dans l\'écran « Règles » du jeu.';

/// Punch It (100HP Gaming) : 9 étapes et gain maximal ×388 (slotcatalog.com).
/// Chance par étape SUPPOSÉE constante, choisie pour que la 9e étape paie ×388 :
/// p = (RTP / 388)^(1/9) ≈ 0,513 ; M(k) = RTP / p^k.
List<OddsBet> punchItHypothesis(double rtp, {int steps = 9, double max = 388}) {
  final p = math.pow(rtp / max, 1 / steps).toDouble();
  return [
    for (var k = 1; k <= steps; k++)
      OddsBet(
        k == 1 ? '1 coup réussi' : '$k coups réussis',
        math.pow(p, k).toDouble(),
        constantRtpMultiplier(rtp, math.pow(p, k).toDouble()),
      ),
  ];
}

const punchItJustification =
    'HYPOTHÈSE : 9 étapes et gain maximal ×388 relevés sur slotcatalog.com (pas chez 100HP Gaming). La chance de '
    'chaque étape n\'est publiée nulle part : elle est SUPPOSÉE constante (≈ 51 %), pour que la 9e étape paie ×388 '
    'avec un RTP de 96 %. Recopiez les multiplicateurs affichés par le jeu.';

/// Règles par défaut d'un jeu, avec leur statut.
RulesHypothesis defaultRulesFor(GameSheet sheet, double rtp) {
  switch (sheet.mechanic) {
    case GameMechanic.rowGrid:
      if (sheet.slug == 'appleoffortune') {
        return RulesHypothesis(
          rows: [
            for (var i = 0; i < appleOfFortuneLosing.length; i++)
              AppleRow(cells: 5, losing: appleOfFortuneLosing[i], multiplier: appleOfFortuneMultipliers[i]),
          ],
          status: ValueStatus.estimated,
          justification: appleOfFortuneJustification,
        );
      }
      final towers = sheet.slug == 'towers';
      final base = [for (var i = 0; i < (towers ? 8 : 10); i++) AppleRow(cells: towers ? 4 : 5, losing: 1)];
      return RulesHypothesis(
        rows: rowsWithCalculatedMultipliers(base, rtp),
        status: ValueStatus.hypothesis,
        justification: towers
            ? 'HYPOTHÈSE : 8 lignes de 4 cases dont 1 dangereuse (niveau le plus simple). L\'éditeur indique '
                  'seulement 5 niveaux de difficulté. Multiplicateurs CALCULÉS : M = RTP / P(atteindre la ligne).'
            : 'HYPOTHÈSE : 10 rangées de 5 pommes dont 1 pourrie par rangée. Multiplicateurs CALCULÉS : '
                  'M = RTP / P(atteindre la rangée). Recopiez les rangées et multiplicateurs affichés par le jeu.',
      );
    case GameMechanic.colors:
      if (sheet.slug == 'double') {
        return const RulesHypothesis(
          colors: [ColorSlot('Noir', 7, 2), ColorSlot('Rouge', 7, 2), ColorSlot('Blanc', 1, 14)],
          status: ValueStatus.hypothesis,
          justification:
              'Couleurs et multiplicateurs ESTIMÉS (Noir ×2, Rouge ×2, Blanc ×14, slotcatalog.com). '
              'Nombre de cases en HYPOTHÈSE : 7 / 7 / 1 sur 15. Recopiez la roue affichée par le jeu.',
        );
      }
      return const RulesHypothesis(
        colors: doubleWheelHypothesis,
        status: ValueStatus.hypothesis,
        justification:
            'HYPOTHÈSE : roue classique de 15 cases (7 rouges ×2, 7 noires ×2, 1 verte ×14). Le RTP '
            'de chaque couleur est CALCULÉ (p·m). Recopiez la roue affichée par le jeu.',
      );
    case GameMechanic.thimbles:
      return RulesHypothesis(
        cups: 3,
        status: sheet.slug == 'kingthimbles' ? ValueStatus.estimated : ValueStatus.hypothesis,
        justification: sheet.slug == 'kingthimbles'
            ? 'ESTIMÉE : 3 gobelets. Des sources secondaires donnent RTP 95 % et gain maximal ×2,85 ; or '
                  '×2,85 = 0,95 × 3, ce qui correspond à 1 gobelet gagnant sur 3. Non confirmé par l\'éditeur.'
            : 'HYPOTHÈSE : 3 gobelets, 1 balle. Vérifiez le nombre de gobelets dans le jeu.',
      );
    case GameMechanic.custom:
      if (sheet.slug == 'thimbles') {
        return const RulesHypothesis(
          bets: [OddsBet('2 balles sous 3 gobelets', 2 / 3, 1.44), OddsBet('1 balle sous 3 gobelets', 1 / 3, 2.88)],
          status: ValueStatus.estimated,
          justification:
              'ESTIMÉE : modes « 1 balle ×2,88 » et « 2 balles ×1,44 » relevés sur des sites d\'avis '
              '1xBet. Probabilités CALCULÉES : 1/3 et 2/3 (3 gobelets), soit un RTP de 96 % pour les deux modes.',
        );
      }
      if (sheet.slug == 'penalty') {
        // Échelle concordante des sites tiers : chaque but double le gain, à partir de ×1,92.
        return RulesHypothesis(
          bets: [
            for (var k = 1; k <= 5; k++)
              OddsBet(k == 1 ? '1 but' : '$k buts de suite', math.pow(0.5, k).toDouble(), 1.92 * math.pow(2, k - 1)),
          ],
          status: ValueStatus.estimated,
          justification: penaltyJustification,
        );
      }
      if (sheet.slug == 'punchit') {
        return RulesHypothesis(
          bets: punchItHypothesis(rtp),
          status: ValueStatus.hypothesis,
          justification: punchItJustification,
        );
      }
      if (sheet.officialMultipliers.isNotEmpty) {
        return RulesHypothesis(
          bets: betsAssumingConstantRtp(rtp, sheet.officialMultipliers),
          status: ValueStatus.hypothesis,
          justification:
              'Multiplicateurs OFFICIELS de l\'éditeur ; probabilités en HYPOTHÈSE : même RTP pour '
              'chaque pari, donc p = RTP / m. L\'éditeur ne publie pas la probabilité de chaque pari.',
        );
      }
      return RulesHypothesis(
        bets: successiveShotsHypothesis(rtp),
        status: ValueStatus.hypothesis,
        justification:
            'HYPOTHÈSE : tirs successifs, 1 chance sur 2 par tir ; encaisser après k buts. '
            'Multiplicateurs CALCULÉS : M = RTP / 0,5^k. Recopiez les probabilités et paiements du jeu.',
      );
    case GameMechanic.mines:
      final official = sheet.officialGridSides.contains(5);
      return RulesHypothesis(
        cells: 25,
        mines: 3,
        status: official ? ValueStatus.official : ValueStatus.hypothesis,
        justification: official
            ? 'Grille 5 × 5 OFFICIELLE (l\'éditeur propose 3×3, 5×5, 7×7, 9×9). Le nombre de mines est choisi par le joueur.'
            : 'HYPOTHÈSE : grille de 25 cases (5 × 5). Le nombre de mines est choisi par le joueur. '
                  'Multiplicateurs CALCULÉS : M = RTP / P(k).',
      );
    case GameMechanic.dice || GameMechanic.coinflip || GameMechanic.crash:
      return RulesHypothesis(
        status: sheet.mechanicConfirmed ? ValueStatus.calculated : ValueStatus.hypothesis,
        justification: sheet.mechanicConfirmed
            ? 'Loi CALCULÉE à partir de la règle du jeu et du RTP.'
            : 'HYPOTHÈSE : mécanique déduite du nom et du visuel du jeu, à confirmer dans le jeu.',
      );
    case GameMechanic.none:
      return const RulesHypothesis(status: ValueStatus.unknown, justification: 'Règles INCONNUES.');
  }
}
