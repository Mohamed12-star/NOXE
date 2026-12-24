/// Moteur des jeux à tirage unique (Dice, Coinflip, Double / Colors, Thimbles).
///
/// Chaque jeu est décrit par ses PARIS : une probabilité de gain p et un
/// multiplicateur m (gain total = m × mise). Pour un pari :
///     E = p·m − 1            (espérance pour 1 misé)
///     RTP implicite = p·m
///     σ = m·√(p·(1 − p))     (écart-type du gain)
///
/// Règles par type de jeu (chaque type a son propre constructeur de paris) :
/// - Dice : tirage uniforme sur [0 ; 100[ ; « sous T » gagne avec p = T/100.
///   Multiplicateur théorique m = RTP / p (à comparer à celui du jeu).
/// - Coinflip : deux faces équiprobables, p = 1/2 ; en série de k lancers
///   tous gagnés, p = (1/2)^k. Multiplicateur théorique m = RTP / p.
/// - Thimbles : une balle sous un gobelet parmi n, p = 1/n, m = RTP·n.
/// - Double / Colors : une roue de N cases colorées ; une couleur de c cases
///   gagne avec p = c/N et paie le multiplicateur affiché par le jeu (saisi par
///   l'admin). Le RTP n'est PAS supposé : il est calculé, p·m.
/// - Paris personnalisés (Penalty, Go Goal, Punch It…) : l'admin recopie
///   chaque pari du jeu avec SA probabilité et SON multiplicateur ; le RTP de
///   chaque pari est calculé, p·m.
library;

import 'dart:math' as math;

enum OddsKind { dice, coinflip, colors, thimbles, custom }

class OddsBet {
  final String label;
  final double probability, multiplier;

  const OddsBet(this.label, this.probability, this.multiplier);

  bool get valid => probability > 0 && probability <= 1 && multiplier >= 1 && multiplier.isFinite;
  double get expectedValue => probability * multiplier - 1;
  double get impliedRtp => probability * multiplier;
  double get sd => multiplier * math.sqrt(probability * (1 - probability));

  Map<String, dynamic> toJson() => {'label': label, 'probability': probability, 'multiplier': multiplier};
  factory OddsBet.fromJson(Map<String, dynamic> j) => OddsBet(
        '${j['label'] ?? ''}',
        (j['probability'] as num?)?.toDouble() ?? 0,
        (j['multiplier'] as num?)?.toDouble() ?? 0,
      );
}

/// Une couleur de la roue (Double / Colors).
class ColorSlot {
  final String name;
  final int slots;
  final double multiplier;

  const ColorSlot(this.name, this.slots, this.multiplier);

  Map<String, dynamic> toJson() => {'name': name, 'slots': slots, 'multiplier': multiplier};
  factory ColorSlot.fromJson(Map<String, dynamic> j) => ColorSlot(
        '${j['name'] ?? ''}',
        (j['slots'] as num?)?.toInt() ?? 0,
        (j['multiplier'] as num?)?.toDouble() ?? 0,
      );

  bool get valid => name.trim().isNotEmpty && slots > 0 && multiplier >= 1;
}

class OddsConfig {
  final OddsKind kind;
  final double rtp;

  /// Thimbles : nombre de gobelets.
  final int cups;

  /// Coinflip : nombre maximal de lancers en série étudiés.
  final int maxStreak;

  /// Double / Colors : la roue.
  final List<ColorSlot> colors;

  /// Paris personnalisés : probabilité et multiplicateur saisis par l'admin.
  final List<OddsBet> customBets;

  const OddsConfig({
    required this.kind,
    this.rtp = 0.97,
    this.cups = 3,
    this.maxStreak = 5,
    this.colors = const [],
    this.customBets = const [],
  });

  /// Configuration exploitable ? (Double exige la roue complète.)
  bool get ready => switch (kind) {
        OddsKind.colors => colors.isNotEmpty && colors.every((c) => c.valid),
        OddsKind.thimbles => cups >= 2,
        OddsKind.custom => customBets.isNotEmpty && customBets.every((b) => b.valid && b.label.trim().isNotEmpty),
        _ => rtp > 0 && rtp < 1,
      };
}

const diceThresholds = [5, 10, 20, 25, 50, 75, 80, 90, 95];

List<OddsBet> oddsBets(OddsConfig c) {
  if (!c.ready) return const [];
  switch (c.kind) {
    case OddsKind.dice:
      return [
        for (final t in diceThresholds) OddsBet('Sous $t', t / 100, c.rtp / (t / 100)),
      ];
    case OddsKind.coinflip:
      return [
        for (var k = 1; k <= c.maxStreak; k++)
          OddsBet(k == 1 ? '1 lancer' : '$k lancers de suite', math.pow(0.5, k).toDouble(), c.rtp / math.pow(0.5, k)),
      ];
    case OddsKind.thimbles:
      return [OddsBet('1 gobelet sur ${c.cups}', 1 / c.cups, c.rtp * c.cups)];
    case OddsKind.colors:
      final total = c.colors.fold<int>(0, (a, s) => a + s.slots);
      return [
        for (final s in c.colors) OddsBet(s.name, s.slots / total, s.multiplier),
      ];
    case OddsKind.custom:
      return c.customBets;
  }
}

/// RTP d'une roue (Double) ou de paris personnalisés : chaque pari a son
/// propre RTP p·m ; on renvoie le plus faible et le plus élevé.
({double min, double max})? wheelRtpRange(OddsConfig c) {
  final bets = oddsBets(c);
  if ((c.kind != OddsKind.colors && c.kind != OddsKind.custom) || bets.isEmpty) return null;
  final r = [for (final b in bets) b.impliedRtp];
  return (min: r.reduce(math.min), max: r.reduce(math.max));
}

/// Lit la roue saisie par l'admin : une couleur par ligne, « nom cases multiplicateur ».
List<ColorSlot>? parseColors(String text) {
  final out = <ColorSlot>[];
  for (final line in text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
    final p = line.split(RegExp(r'[\s;]+'));
    if (p.length < 3) return null;
    final m = double.tryParse(p.last.replaceAll(',', '.').replaceAll('x', ''));
    final n = int.tryParse(p[p.length - 2]);
    final name = p.sublist(0, p.length - 2).join(' ');
    final s = ColorSlot(name, n ?? 0, m ?? 0);
    if (!s.valid) return null;
    out.add(s);
  }
  return out;
}

/// Lit les paris personnalisés : un pari par ligne, « nom  probabilité%  multiplicateur »
/// (ex. « Tir en haut à gauche 40 2,4 »). Renvoie null si une ligne est invalide.
List<OddsBet>? parseCustomBets(String text) {
  final out = <OddsBet>[];
  for (final line in text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
    final p = line.split(RegExp(r'[\s;]+'));
    if (p.length < 3) return null;
    final m = double.tryParse(p.last.replaceAll(',', '.').replaceAll('x', ''));
    final prob = double.tryParse(p[p.length - 2].replaceAll(',', '.').replaceAll('%', ''));
    final name = p.sublist(0, p.length - 2).join(' ');
    if (m == null || prob == null || name.isEmpty) return null;
    final b = OddsBet(name, prob / 100, m);
    if (!b.valid || prob >= 100) return null;
    out.add(b);
  }
  return out;
}

/// HYPOTHÈSE explicite, proposée à l'admin et jamais appliquée seule : si
/// l'éditeur applique le même RTP à chaque pari, alors p = RTP / m.
List<OddsBet> betsAssumingConstantRtp(double rtp, List<double> multipliers) => [
      for (final m in multipliers)
        if (m > 1 && rtp > 0 && rtp < 1) OddsBet('Multiplicateur ×${_fmt(m)}', rtp / m, m),
    ];

String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString().replaceAll('.', ',');
