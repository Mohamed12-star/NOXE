import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/odds_engine.dart';
import 'package:noxe/widgets/casino_member_picks.dart';

void main() {
  final rng = math.Random(7);

  test('Thimbles 2 balles : un gobelet parmi 3 est désigné', () {
    for (var i = 0; i < 50; i++) {
      final p = playPlanFor(
        slug: 'thimbles',
        kind: OddsKind.custom,
        bet: const OddsBet('2 balles sous 3 gobelets', 2 / 3, 1.44),
        rng: rng,
      )!;
      expect(p.steps.single.options, ['1', '2', '3']);
      expect(p.footer, 'Mode « 2 balles » • choisissez le gobelet ${p.steps.single.chosen + 1}');
    }
  });

  test('King Thimbles : n gobelets', () {
    final p = playPlanFor(
      slug: 'kingthimbles',
      kind: OddsKind.thimbles,
      bet: const OddsBet('1 gobelet sur 4', 0.25, 3.8),
      rng: rng,
      cups: 4,
    )!;
    expect(p.steps.single.options.length, 4);
    expect(p.footer, startsWith('Choisissez le gobelet '));
  });

  test('Coinflip : une face par lancer', () {
    final p = playPlanFor(slug: 'coinflip', kind: OddsKind.coinflip, bet: const OddsBet('3 lancers de suite', 0.125, 7.76), rng: rng)!;
    expect(p.steps.length, 3);
    expect(p.steps.every((s) => coinFaces.contains(s.choice)), isTrue);
    final one = playPlanFor(slug: 'coinflip', kind: OddsKind.coinflip, bet: const OddsBet('1 lancer', 0.5, 1.94), rng: rng)!;
    expect(one.footer, anyOf('Misez sur Pile', 'Misez sur Face'));
  });

  test('Penalty : une direction par tir ; Double : la couleur du pari ; Dice : le seuil', () {
    final pen = playPlanFor(slug: 'penalty', kind: OddsKind.custom, bet: const OddsBet('2 buts de suite', 0.25, 3.84), rng: rng)!;
    expect(pen.steps.length, 2);
    expect(pen.steps.every((s) => shotDirections.contains(s.choice)), isTrue);
    final dbl = playPlanFor(
      slug: 'double',
      kind: OddsKind.colors,
      bet: const OddsBet('Rouge', 7 / 15, 2),
      rng: rng,
      colors: const [ColorSlot('Noir', 7, 2), ColorSlot('Rouge', 7, 2), ColorSlot('Blanc', 1, 14)],
    )!;
    expect(dbl.steps.single.choice, 'Rouge');
    final dice = playPlanFor(slug: 'dice', kind: OddsKind.dice, bet: const OddsBet('Sous 80', 0.8, 1.21), rng: rng)!;
    expect(dice.footer, 'Réglez le seuil sur 80 et misez « Sous »');
    expect(playPlanFor(slug: 'gogoal', kind: OddsKind.custom, bet: const OddsBet('x', 0.5, 1.9), rng: rng), isNull);
  });
}
