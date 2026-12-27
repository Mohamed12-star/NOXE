import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../casino_math/apple_engine.dart';
import '../casino_math/odds_engine.dart';
import '../services/casino_data_repository.dart';
import '../services/casino_repository.dart';

const _orange = Color(0xFFFF8A00);
const _pink = Color(0xFFFF3D57);
const _dark = Color(0xFF1C1B2E);

/// [count] cases distinctes parmi 1..[cells], tirées au hasard (même chance
/// pour chaque case : le jeu ne laisse rien deviner d'autre).
List<int> drawCells(int cells, int count, math.Random rng) {
  final all = [for (var i = 1; i <= cells; i++) i]..shuffle(rng);
  return (all.take(count.clamp(0, cells)).toList())..sort();
}

/// Une case par rangée, de la rangée 1 (en bas) à [rows.length].
List<int> drawPath(List<AppleRow> rows, math.Random rng) => [for (final r in rows) rng.nextInt(r.cells) + 1];

// ------------------------------------------------------------ cases à jouer

/// Apple of Fortune : la case N23 de chaque rangée jusqu'à la rangée où
/// encaisser. La rangée 1 est en bas, comme dans le jeu.
class ApplePathCard extends StatelessWidget {
  final List<AppleRow> rows;
  final List<int> path;

  const ApplePathCard({super.key, required this.rows, required this.path});

  @override
  Widget build(BuildContext context) {
    return _PicksFrame(
      title: 'CASES N23',
      footer: 'Encaissez après la rangée ${path.length}',
      child: Column(
        children: [
          for (var i = path.length - 1; i >= 0; i--)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 74,
                    child: Text(
                      'Rangée ${i + 1}',
                      style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
                  for (var c = 1; c <= rows[i].cells; c++)
                    Expanded(
                      child: _Cell(number: c, picked: c == path[i]),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            [for (var i = 0; i < path.length; i++) 'R${i + 1} : case ${path[i]}'].join('   •   '),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// Mines : les cases N23 à ouvrir sur la grille.
class MinesPicksCard extends StatelessWidget {
  final int cells;
  final List<int> picks;

  const MinesPicksCard({super.key, required this.cells, required this.picks});

  @override
  Widget build(BuildContext context) {
    final cols = math.sqrt(cells).round().clamp(2, 10);
    return _PicksFrame(
      title: 'CASES N23',
      footer: 'Ouvrez ces ${picks.length} case${picks.length > 1 ? 's' : ''} puis encaissez',
      child: Column(
        children: [
          GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [for (var c = 1; c <= cells; c++) _Cell(number: c, picked: picks.contains(c))],
          ),
          const SizedBox(height: 8),
          Text(
            'Case${picks.length > 1 ? 's' : ''} ${picks.join(', ')}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final int number;
  final bool picked;

  const _Cell({required this.number, required this.picked});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(3),
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: picked ? const LinearGradient(colors: [_orange, _pink]) : null,
            color: picked ? null : Colors.white.withValues(alpha: 0.08),
            border: Border.all(color: picked ? Colors.white : Colors.white24, width: picked ? 2 : 1),
          ),
          child: picked
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
              : Text('$number', style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ),
      ),
    );
  }
}

class _PicksFrame extends StatelessWidget {
  final String title;
  final String footer;
  final Widget child;
  final String note;

  const _PicksFrame({
    required this.title,
    required this.footer,
    required this.child,
    this.note = 'Cases tirées au hasard par N23 : dans ce jeu, chaque case a la même chance.',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(color: _dark, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 13),
          ),
          const SizedBox(height: 12),
          child,
          const SizedBox(height: 10),
          Text(
            footer,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFFFB066), fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            note,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ quoi jouer (tirage unique)

/// Une étape du coup à jouer : les choix possibles et celui retenu par N23.
class PlayStep {
  final String label;
  final List<String> options;
  final int chosen;

  const PlayStep(this.label, this.options, this.chosen);

  String get choice => options[chosen];
}

/// Ce que le membre doit jouer pour la cote N23 : quel gobelet, quelle face,
/// quelle direction, quelle couleur… Seul le pari choisi fixe les chances ;
/// la position est tirée au hasard, chaque position ayant la même chance.
class PlayPlan {
  final String title;
  final List<PlayStep> steps;
  final String footer;
  final String note;

  const PlayPlan({required this.title, required this.steps, required this.footer, required this.note});
}

/// Nombre en tête d'un libellé (« 3 buts de suite » → 3), [fallback] sinon.
int leadingCount(String label, [int fallback = 1]) =>
    int.tryParse(RegExp(r'^\s*(\d+)').firstMatch(label)?.group(1) ?? '') ?? fallback;

const coinFaces = ['Pile', 'Face'];
const shotDirections = ['Gauche', 'Centre', 'Droite'];

/// Le coup à jouer pour [bet], selon le type de jeu ; null s'il n'y a rien à préciser.
PlayPlan? playPlanFor({
  required String slug,
  required OddsKind kind,
  required OddsBet bet,
  required math.Random rng,
  int cups = 3,
  List<ColorSlot> colors = const [],
}) {
  final label = bet.label.toLowerCase();
  if (kind == OddsKind.thimbles || label.contains('gobelet')) {
    final n = kind == OddsKind.thimbles
        ? cups
        : int.tryParse(RegExp(r'(\d+)\s*gobelets').firstMatch(label)?.group(1) ?? '') ?? 3;
    final balls = kind == OddsKind.thimbles ? 1 : leadingCount(label);
    final pick = rng.nextInt(n);
    return PlayPlan(
      title: 'GOBELET N23',
      steps: [
        PlayStep('Gobelet', [for (var i = 1; i <= n; i++) '$i'], pick),
      ],
      footer: balls > 1
          ? 'Mode « $balls balles » • choisissez le gobelet ${pick + 1}'
          : 'Choisissez le gobelet ${pick + 1}',
      note: 'Gobelet tiré au hasard par N23 : chaque gobelet a la même chance. Gobelets numérotés de gauche à droite.',
    );
  }
  switch (kind) {
    case OddsKind.coinflip:
      final k = leadingCount(label);
      final faces = [for (var i = 0; i < k; i++) rng.nextInt(2)];
      return PlayPlan(
        title: 'FACE N23',
        steps: [for (var i = 0; i < k; i++) PlayStep('Lancer ${i + 1}', coinFaces, faces[i])],
        footer: k == 1 ? 'Misez sur ${coinFaces[faces[0]]}' : 'Enchaînez les $k lancers, puis encaissez',
        note: 'Faces tirées au hasard par N23 : pile et face ont la même chance.',
      );
    case OddsKind.colors:
      final names = [for (final c in colors) c.name];
      final i = names.indexOf(bet.label);
      if (i < 0) return null;
      return PlayPlan(
        title: 'COULEUR N23',
        steps: [PlayStep('Couleur', names, i)],
        footer: 'Misez sur ${bet.label}',
        note: 'Couleur choisie par N23 : celle qui sort le plus souvent sur la roue.',
      );
    case OddsKind.dice:
      final t = leadingCount(label.replaceAll(RegExp(r'[^0-9]'), ''), 50);
      return PlayPlan(
        title: 'PARI N23',
        steps: [
          PlayStep('Pari', const ['Sous', 'Au-dessus'], 0),
        ],
        footer: 'Réglez le seuil sur $t et misez « Sous »',
        note: 'Le dé est tiré au hasard : seul le seuil fixe vos chances.',
      );
    case OddsKind.custom:
      if (slug == 'penalty' || slug == 'penaltyduel') {
        final k = slug == 'penalty' ? leadingCount(label) : 1;
        return PlayPlan(
          title: 'TIRS N23',
          steps: [
            for (var i = 0; i < k; i++) PlayStep('Tir ${i + 1}', shotDirections, rng.nextInt(shotDirections.length)),
          ],
          footer: k == 1 ? 'Tirez, puis encaissez' : 'Marquez les $k tirs, puis encaissez',
          note: 'Directions tirées au hasard par N23 : aucune direction n\'est connue pour être plus sûre.',
        );
      }
      if (slug == 'punchit') {
        final k = leadingCount(label);
        return PlayPlan(
          title: 'COMBATS N23',
          steps: const [],
          footer: 'Réussissez $k coup${k > 1 ? 's' : ''}, puis encaissez',
          note: 'Arrêtez-vous dès la cote atteinte : continuer augmente le risque de tout perdre.',
        );
      }
      return null;
    case OddsKind.thimbles:
      return null;
  }
}

/// Carte « quoi jouer » des jeux à tirage unique.
class PlayPlanCard extends StatelessWidget {
  final PlayPlan plan;

  const PlayPlanCard({super.key, required this.plan});

  @override
  Widget build(BuildContext context) {
    return _PicksFrame(
      title: plan.title,
      footer: plan.footer,
      note: plan.note,
      child: Column(
        children: [
          for (final st in plan.steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 74,
                    child: Text(
                      st.label,
                      style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
                  for (var i = 0; i < st.options.length; i++)
                    Expanded(
                      child: _Choice(text: st.options[i], picked: i == st.chosen),
                    ),
                ],
              ),
            ),
          if (plan.steps.length > 1) ...[
            const SizedBox(height: 8),
            Text(
              [for (final st in plan.steps) '${st.label} : ${st.choice}'].join('   •   '),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ],
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final String text;
  final bool picked;

  const _Choice({required this.text, required this.picked});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Container(
        height: 46,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: picked ? const LinearGradient(colors: [_orange, _pink]) : null,
          color: picked ? null : Colors.white.withValues(alpha: 0.08),
          border: Border.all(color: picked ? Colors.white : Colors.white24, width: picked ? 2 : 1),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            style: TextStyle(
              color: picked ? Colors.white : Colors.white38,
              fontWeight: picked ? FontWeight.w900 : FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ choix du mode

/// Le membre choisit son mode de jeu (1 ou 2 balles, seuil du dé, nombre de
/// mines…) ; le mode conseillé par N23 est signalé.
class ModeSelector extends StatelessWidget {
  final String title;
  final List<String> labels;
  final int selected;
  final int? recommended;
  final ValueChanged<int> onSelect;

  const ModeSelector({
    super.key,
    required this.title,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.recommended,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x22000000)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
          const SizedBox(height: 4),
          const Text(
            'Choisissez le mode que vous jouez : la cote et le coup à jouer s\'adaptent.',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < labels.length; i++)
                ChoiceChip(
                  label: Text(i == recommended ? '${labels[i]} (conseillé)' : labels[i]),
                  selected: i == selected,
                  onSelected: (_) => onSelect(i),
                  selectedColor: _orange,
                  labelStyle: TextStyle(
                    color: i == selected ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w700,
                  ),
                  showCheckmark: false,
                ),
            ],
          ),
          if (recommended != null) ...[
            const SizedBox(height: 8),
            const Text(
              '« conseillé » = le mode le plus sûr selon N23',
              style: TextStyle(color: Colors.black45, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nombres de mines proposés au membre sur une grille de [cells] cases.
List<int> minesChoices(int cells, int current) {
  final set = {1, 2, 3, 4, 5, 6, 8, 10, 15, 20, 24, current}..removeWhere((m) => m < 1 || m >= cells);
  return set.toList()..sort();
}

// ------------------------------------------------------------ présentation du jeu

/// Explique le jeu et la marche à suivre avant le premier lancement.
class GameGuideCard extends StatelessWidget {
  final CasinoGameSettings settings;
  final CasinoBookmaker bookmaker;

  /// Nom du jeu : sa fiche du catalogue décrit les jeux à tirage unique.
  final String? gameName;

  const GameGuideCard({super.key, required this.settings, required this.bookmaker, this.gameName});

  static String gameText(CasinoGameSettings s, [String? gameName]) {
    switch (s.engine) {
      case CasinoEngine.apple:
        final r = s.rows;
        if (r.isEmpty) return 'Choisissez une case par rangée en montant.';
        final l = r.first.losing;
        final same = r.every((x) => x.losing == l);
        final traps = same
            ? 'avec $l case${l > 1 ? 's' : ''} piégée${l > 1 ? 's' : ''} par rangée'
            : 'avec ${r.map((x) => x.losing).join(', ')} cases piégées en montant : plus on monte, plus c\'est risqué';
        return '${r.length} rangées de ${r.first.cells} cases, $traps. Choisissez une case par rangée en partant '
            'du bas : chaque rangée passée augmente le multiplicateur, et vous pouvez encaisser à tout moment.';
      case CasinoEngine.mines:
        final c = s.minesConfig;
        return 'Une grille de ${c.cells} cases cache ${c.mines} mine${c.mines > 1 ? 's' : ''}. Chaque case sûre '
            'ouverte augmente le gain ; encaissez avant de tomber sur une mine.';
      case CasinoEngine.crash:
        return 'Le multiplicateur monte puis s\'arrête d\'un coup. Encaissez avant l\'arrêt pour gagner '
            'votre mise × le multiplicateur.';
      case CasinoEngine.odds:
        final sheet = gameName == null ? null : sheetForGame(gameName);
        if (sheet != null && sheet.mechanicConfirmed && sheet.rules.isNotEmpty) {
          return sheet.rules;
        }
        return 'Un tirage par partie : choisissez un pari, et s\'il sort vous gagnez votre mise × sa cote.';
      case CasinoEngine.none:
        return '';
    }
  }

  static String playStep(CasinoEngine e) => switch (e) {
    CasinoEngine.apple || CasinoEngine.mines => 'Jouez les cases N23 et encaissez au moment indiqué.',
    CasinoEngine.crash => 'Encaissez à la cote N23.',
    _ => 'Jouez le pari indiqué à la cote N23.',
  };

  @override
  Widget build(BuildContext context) {
    final code = bookmaker.promoCode.isEmpty ? 'N23' : bookmaker.promoCode;
    final steps = [
      'Créez votre compte ${bookmaker.name} avec le code promo $code.',
      'Ouvrez le jeu sur ${bookmaker.name}.',
      'Appuyez sur « Lancer l\'analyse ».',
      playStep(settings.engine),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.menu_book_rounded, color: _orange),
              SizedBox(width: 8),
              Text('Comment ça marche', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            ],
          ),
          const SizedBox(height: 8),
          Text(gameText(settings, gameName), style: const TextStyle(height: 1.45)),
          const SizedBox(height: 10),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: _orange,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(steps[i], style: const TextStyle(height: 1.4))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ accès code N23

String _accessKey(CasinoBookmaker b) => 'casino_n23_code_${b.name.toLowerCase()}';

Future<bool> hasConfirmedN23(CasinoBookmaker b) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_accessKey(b)) ?? false;
}

Future<void> confirmN23(CasinoBookmaker b) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_accessKey(b), true);
}

/// Avant le premier lancement : l'abonné confirme avoir créé son compte avec
/// le code N23. Les pronostics ne s'ouvrent qu'après cette confirmation.
class N23AccessGate extends StatefulWidget {
  final CasinoBookmaker bookmaker;
  final VoidCallback onConfirmed;

  const N23AccessGate({super.key, required this.bookmaker, required this.onConfirmed});

  @override
  State<N23AccessGate> createState() => _N23AccessGateState();
}

class _N23AccessGateState extends State<N23AccessGate> {
  bool _checked = false;

  @override
  Widget build(BuildContext context) {
    final b = widget.bookmaker;
    final code = b.promoCode.isEmpty ? 'N23' : b.promoCode;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white,
        border: Border.all(color: const Color(0xFF7C4DFF), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Accès réservé aux abonnés N23', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
          const SizedBox(height: 6),
          Text(
            'Les pronostics Casino N23 passent uniquement avec un compte ${b.name} créé avec le code promo $code.',
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _checked = !_checked),
            child: Row(
              children: [
                Checkbox(value: _checked, onChanged: (v) => setState(() => _checked = v ?? false)),
                Expanded(child: Text('J\'ai créé mon compte ${b.name} avec le code $code')),
              ],
            ),
          ),
          const SizedBox(height: 6),
          ElevatedButton(
            onPressed: _checked
                ? () async {
                    await confirmN23(b);
                    widget.onConfirmed();
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C4DFF),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Accéder aux pronostics'),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ plan de mise Crash

/// Tranches de cotes visées et leur poids : entre ×1,20 et ×3 le plus
/// souvent, entre ×3 et ×5 plus rarement. La cote est tirée au centième dans
/// sa tranche (ex. ×1,37, ×2,15, ×4,62).
const crashPlanBands = [
  (min: 1.20, max: 2.00, weight: 45.0),
  (min: 2.00, max: 3.00, weight: 35.0),
  (min: 3.00, max: 4.00, weight: 13.0),
  (min: 4.00, max: 5.00, weight: 7.0),
];

/// Écarts de base entre deux mises : 30 s, 1 min ou 2 min, deux fois de suite
/// chacun ; chaque paire est décalée de quelques secondes (± [crashGapJitter]).
const crashPlanGaps = [Duration(seconds: 30), Duration(minutes: 1), Duration(minutes: 2)];

/// Décalage maximal d'un écart, en part de l'écart (0,2 : 30 s → 24 à 36 s).
const crashGapJitter = 0.2;

/// Première mise : entre 40 et 80 secondes après le clic (le temps d'ouvrir le jeu).
const crashFirstDelay = (min: 40, max: 80);

class CrashPlanStep {
  final DateTime at;
  final double target;

  const CrashPlanStep(this.at, this.target);
}

/// Plan de [count] mises, à la seconde près, la première 40 à 80 s après
/// [now]. Les cotes sont tirées selon [crashPlanBands] (sans dépasser [max]) ;
/// les écarts vont par deux : 2 × ~30 s, 2 × ~1 min, 2 × ~2 min, dans un
/// ordre au hasard. L'heure sert seulement à organiser les mises : elle ne
/// change pas la chance de chaque partie.
List<CrashPlanStep> crashPlan(DateTime now, math.Random rng, {int count = 8, double? max}) {
  final bands = [
    for (final b in crashPlanBands)
      if (max == null || b.min < max) (min: b.min, max: max == null ? b.max : math.min(b.max, max), weight: b.weight),
  ];
  final total = bands.fold<double>(0, (a, b) => a + b.weight);
  double draw() {
    var r = rng.nextDouble() * total;
    var band = bands.last;
    for (final b in bands) {
      r -= b.weight;
      if (r <= 0) {
        band = b;
        break;
      }
    }
    final cents = (100 * (band.min + rng.nextDouble() * (band.max - band.min))).floor();
    return cents / 100;
  }

  final gaps = <Duration>[];
  while (gaps.length < count) {
    final base = crashPlanGaps[rng.nextInt(crashPlanGaps.length)].inSeconds;
    final spread = (base * crashGapJitter).round();
    final g = Duration(seconds: base - spread + rng.nextInt(2 * spread + 1));
    gaps
      ..add(g)
      ..add(g);
  }
  var at = DateTime(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
    now.second,
  ).add(Duration(seconds: crashFirstDelay.min + rng.nextInt(crashFirstDelay.max - crashFirstDelay.min + 1)));
  final steps = <CrashPlanStep>[];
  for (var i = 0; i < count; i++) {
    steps.add(CrashPlanStep(at, draw()));
    at = at.add(gaps[i]);
  }
  return steps;
}

/// Chance réelle qu'un jeu Crash atteigne [target] : P(M ≥ x) = RTP / x.
double crashChance(double rtp, double target) => target <= 0 ? 0 : (rtp / target).clamp(0.0, 1.0);

/// Heure à la seconde : « 14:32:07 ».
String clockLabel(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}
