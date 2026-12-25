import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../casino_math/apple_engine.dart';
import '../casino_math/crash_engine.dart';
import '../casino_math/mines_engine.dart';
import '../casino_math/odds_engine.dart';
import '../casino_math/value_status.dart';
import '../casino_math/version.dart';
import '../services/casino_data_repository.dart';
import '../services/casino_repository.dart';
import '../theme/app_theme.dart';
import 'casino_charts.dart';
import 'casino_member_picks.dart';

// ------------------------------------------------------------ formats (français)

String pct(double v, {int digits = 1}) => v.isNaN ? '—' : '${(v * 100).toStringAsFixed(digits).replaceAll('.', ',')} %';
String num2(double v, {int digits = 2}) => v.isNaN ? '—' : v.toStringAsFixed(digits).replaceAll('.', ',');
String mult(double v) => '×${v == v.roundToDouble() ? v.toStringAsFixed(0) : num2(v)}';
String pValue(double p) => p < 0.001 ? '< 0,001' : num2(p, digits: 3);
String dateTime(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} à ${two(d.hour)}:${two(d.minute)}';
}

const _violet = Color(0xFF7C4DFF);
const _orange = Color(0xFFFF8A00);
const _ok = Color(0xFF16A34A);
const _warn = Color(0xFFE8590C);

/// Couleur du niveau de risque selon la probabilité de perdre la mise.
Color riskColor(double loss) => loss < .3 ? _ok : (loss < .6 ? _orange : const Color(0xFFDC2626));
String riskLabel(double loss) => loss < .3 ? 'Risque modéré' : (loss < .6 ? 'Risque élevé' : 'Risque très élevé');

// ------------------------------------------------------------ panneau principal

/// Analyse mathématique d'un jeu (page d'un jeu du Casino, membres VIP).
class CasinoAnalysisPanel extends StatefulWidget {
  final CasinoBookmaker bookmaker;
  final CasinoGame game;

  /// Vue détaillée (probabilités, tests, graphiques) : écran admin seulement.
  /// Les membres ne voient que la cote conseillée.
  final bool detailed;

  const CasinoAnalysisPanel({super.key, required this.bookmaker, required this.game, this.detailed = false});

  @override
  State<CasinoAnalysisPanel> createState() => _CasinoAnalysisPanelState();
}

class _CasinoAnalysisPanelState extends State<CasinoAnalysisPanel> {
  late final String _key = casinoGameKey(widget.bookmaker.name, widget.game.name);
  late final Stream<CasinoGameSettings> _settings = casinoData.settings(_key, widget.game.name);
  late final Stream<List<CasinoAnalysisLog>> _history = casinoData.myAnalyses(_key);

  bool _running = false;
  String? _error;
  DateTime? _at;
  CrashAnalysis? _crash;
  AppleAnalysis? _apple;
  MinesConfig? _mines;
  OddsConfig? _odds;

  /// Cases N23 du dernier lancement (Apple : une par rangée ; Mines : la grille).
  List<int>? _picks;

  /// Coup à jouer du dernier tirage unique (gobelet, face, direction…).
  PlayPlan? _play;

  /// Mode choisi par le membre (tirage unique : index du pari ; Mines : nombre de mines).
  int? _betIndex;
  int? _minesChoice;

  void _chooseBet(OddsConfig c, int i) {
    final bets = oddsBets(c);
    if (i < 0 || i >= bets.length) return;
    setState(() {
      _betIndex = i;
      _play = playPlanFor(
        slug: sheetForGame(widget.game.name).slug,
        kind: c.kind,
        bet: bets[i],
        rng: _rng,
        cups: c.cups,
        colors: c.colors,
      );
    });
  }

  void _chooseMines(int m) {
    final base = _mines;
    if (base == null) return;
    final c = MinesConfig(cells: base.cells, mines: m, rtp: base.rtp);
    setState(() {
      _minesChoice = m;
      _mines = c;
      _picks = drawCells(c.cells, minesCotePicks(c), _rng);
    });
  }

  /// Plan de mise Crash (heures et cotes visées), dévoilé une mise par clic.
  List<CrashPlanStep>? _plan;
  int _planIndex = -1;

  /// Mise suivante du plan : la première dont l'heure n'est pas passée ; un
  /// nouveau plan est tiré quand il n'en reste plus.
  void _nextPlanStep(DateTime now, double? max) {
    var i = _planIndex + 1;
    final plan = _plan;
    while (plan != null && i < plan.length && plan[i].at.isBefore(now)) {
      i++;
    }
    if (plan == null || i >= plan.length) {
      _plan = crashPlan(now, _rng, max: max);
      i = 0;
    }
    _planIndex = i;
  }

  CrashPlanStep? get _step => (_plan == null || _planIndex < 0) ? null : _plan![_planIndex];

  /// Membres : confirmation du compte créé avec le code N23 (null = lecture en cours).
  bool? _n23Confirmed;
  final _rng = math.Random.secure();

  @override
  void initState() {
    super.initState();
    if (widget.detailed) {
      _n23Confirmed = true;
    } else {
      hasConfirmedN23(widget.bookmaker).then((v) {
        if (mounted) setState(() => _n23Confirmed = v);
      });
    }
  }

  Future<void> _run(CasinoGameSettings s) async {
    if (_running) return; // pas de double lancement
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      if (s.engine == CasinoEngine.odds) {
        // Tirage unique : loi exacte à partir des règles, aucune donnée nécessaire.
        await Future<void>.delayed(const Duration(milliseconds: 350));
        final c = s.oddsConfig;
        final bets = oddsBets(c);
        final keep = _betIndex != null && _betIndex! < bets.length ? bets[_betIndex!] : null;
        final best = keep ?? oddsCoteBet(bets);
        setState(() {
          _betIndex = best == null ? null : bets.indexOf(best);
          _odds = c;
          _play = best == null
              ? null
              : playPlanFor(
                  slug: sheetForGame(widget.game.name).slug,
                  kind: c.kind,
                  bet: best,
                  rng: _rng,
                  cups: c.cups,
                  colors: c.colors,
                );
          _mines = null;
          _crash = null;
          _apple = null;
          _at = DateTime.now();
        });
        casinoData.logAnalysis({
          'game': _key,
          'gameName': widget.game.name,
          'bookmaker': widget.bookmaker.name,
          'engine': 'odds',
          'engineVersion': casinoEngineVersion,
          'algorithm': 'Probabilités exactes du tirage : E = p·m − 1',
          'rounds': 0,
          'target': best?.multiplier,
          'probability': best?.probability,
          'modelBeatsBaseline': false,
        }).ignore();
        return;
      }
      if (s.engine == CasinoEngine.mines) {
        // Loi exacte à partir des règles : aucune donnée nécessaire.
        await Future<void>.delayed(const Duration(milliseconds: 350));
        final base = s.minesConfig;
        final m = _minesChoice;
        final c = m != null && m < base.cells ? MinesConfig(cells: base.cells, mines: m, rtp: base.rtp) : base;
        setState(() {
          _mines = c;
          _picks = drawCells(c.cells, minesCotePicks(c), _rng);
          _odds = null;
          _crash = null;
          _apple = null;
          _at = DateTime.now();
        });
        casinoData.logAnalysis({
          'game': _key,
          'gameName': widget.game.name,
          'bookmaker': widget.bookmaker.name,
          'engine': 'mines',
          'engineVersion': casinoEngineVersion,
          'algorithm': 'Loi hypergéométrique : P(k) = C(N − m, k) / C(N, k)',
          'rounds': 0,
          'target': minesCotePicks(c),
          'probability': c.survival(minesCotePicks(c)),
          'modelBeatsBaseline': false,
        }).ignore();
        return;
      }
      final rounds = await casinoData.loadRounds(_key);
      // Laisse l'animation démarrer avant le calcul.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final now = DateTime.now();
      if (s.engine == CasinoEngine.crash) {
        final a = analyzeCrash([
          for (final r in rounds)
            if (r.multiplier != null) r.multiplier!,
        ], s.crashConfig);
        setState(() {
          _crash = a;
          _nextPlanStep(DateTime.now(), s.maxMultiplier ?? sheetForGame(widget.game.name).estimatedMax);
          _apple = null;
          _mines = null;
          _odds = null;
          _at = now;
        });
        casinoData.logAnalysis({
          'game': _key,
          'gameName': widget.game.name,
          'bookmaker': widget.bookmaker.name,
          'engine': 'crash',
          'engineVersion': casinoEngineVersion,
          'algorithm': a.algorithm,
          'rounds': a.n,
          'target': s.mainTarget,
          'probability': a.nextProbability,
          'modelBeatsBaseline': a.model?.beatsBaseline ?? false,
          if (a.model != null) 'modelSkill': a.model!.skill,
          'lastRoundAt': rounds.isEmpty ? null : rounds.last.at,
        }).ignore();
      } else {
        final obs = [
          for (final r in rounds)
            if (r.row != null && r.losing.isNotEmpty) AppleObservation(r.row!, r.losing),
        ];
        final a = analyzeApple(s.rows, obs);
        setState(() {
          _apple = a;
          final stop = appleStopRow(a);
          _picks = stop == 0 ? null : drawPath(s.rows.take(stop).toList(), _rng);
          _crash = null;
          _mines = null;
          _odds = null;
          _at = now;
        });
        casinoData.logAnalysis({
          'game': _key,
          'gameName': widget.game.name,
          'bookmaker': widget.bookmaker.name,
          'engine': 'apple',
          'engineVersion': casinoEngineVersion,
          'algorithm': a.algorithm,
          'rounds': a.n,
          'target': 1,
          'probability': s.rows.isEmpty ? null : s.rows.first.survival,
          'modelBeatsBaseline': false,
        }).ignore();
      }
    } catch (e) {
      setState(() => _error = 'L\'analyse n\'a pas pu être faite (connexion ou droits d\'accès). Réessayez. ($e)');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<CasinoGameSettings>(
      stream: _settings,
      builder: (context, snap) {
        final s = snap.data;
        if (s == null) {
          return snap.hasError
              ? _InfoCard(icon: Icons.lock_outline_rounded, text: 'Analyse indisponible pour le moment.')
              : const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
        }
        if (s.engine == CasinoEngine.none) {
          return const _InfoCard(
            icon: Icons.functions_rounded,
            text:
                'Pas encore de moteur mathématique pour ce jeu. '
                'Ses règles ne sont pas assez documentées pour calculer des probabilités fiables.',
          );
        }
        if (!s.enabled) {
          return const _InfoCard(
            icon: Icons.pause_circle_outline_rounded,
            text: 'Analyse désactivée par l\'équipe N23.',
          );
        }
        if (s.engine == CasinoEngine.odds && !s.oddsConfig.ready) {
          return const _InfoCard(
            icon: Icons.donut_large_rounded,
            text: 'Les règles de ce jeu ne sont pas encore renseignées.',
          );
        }
        if (s.engine == CasinoEngine.apple && s.rows.isEmpty) {
          return const _InfoCard(
            icon: Icons.grid_view_rounded,
            text: 'Les règles de la grille de ce jeu ne sont pas encore renseignées.',
          );
        }
        // Membres : pas de cote calculée sur des règles provisoires, sauf si
        // l'admin l'autorise. L'admin, lui, voit toujours l'analyse complète.
        if (!widget.detailed && !s.availableToMembers) {
          return const _InfoCard(
            icon: Icons.hourglass_top_rounded,
            text: 'Les règles de ce jeu sont en cours de vérification par l\'équipe N23.',
          );
        }
        if (_n23Confirmed == null) return const SizedBox(height: 80);
        if (_n23Confirmed == false) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GameGuideCard(settings: s, bookmaker: widget.bookmaker, gameName: widget.game.name),
              const SizedBox(height: 14),
              N23AccessGate(bookmaker: widget.bookmaker, onConfirmed: () => setState(() => _n23Confirmed = true)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.detailed) ...[
              GameGuideCard(settings: s, bookmaker: widget.bookmaker, gameName: widget.game.name),
              const SizedBox(height: 14),
            ],
            _LaunchCard(engine: s.engine, running: _running, detailed: widget.detailed, onRun: () => _run(s)),
            if (widget.detailed && s.rulesStatus.index >= ValueStatus.estimated.index) ...[
              const SizedBox(height: 12),
              _InfoCard(
                icon: Icons.science_outlined,
                text:
                    '${s.rulesNote.startsWith(s.rulesStatus.label) ? s.rulesNote : 'Règles : ${s.rulesStatus.label}. ${s.rulesNote}'} Les résultats en dépendent : ce sont des '
                    'calculs sous hypothèse, pas des données officielles ni une prédiction.',
                color: const Color(0xFFE8590C),
              ),
            ],
            if (widget.detailed && s.rtpStatus != ValueStatus.official) ...[
              const SizedBox(height: 8),
              _InfoCard(
                icon: Icons.percent_rounded,
                text: 'RTP ${pct(s.rtp, digits: 2)} : ${s.rtpStatus.label}.',
                color: const Color(0xFFE8590C),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              _InfoCard(icon: Icons.error_outline_rounded, text: _error!, color: AppColors.fail),
            ],
            if (!widget.detailed && !_running) ...[
              if (_crash != null) ...[
                const SizedBox(height: 16),
                if (_step != null) ...[
                  CoteCard(
                    cote: mult(_step!.target),
                    detail:
                        'Misez à ${clockLabel(_step!.at)} • passe environ '
                        '${(crashChance(s.rtp, _step!.target) * 100).round()} fois sur 100',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Une mise par clic. L\'heure organise vos mises : elle ne change pas vos chances. '
                    'Après 2 pertes de suite, faites une pause, et ne doublez jamais la mise pour vous refaire.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textGrey, fontSize: 12),
                  ),
                ] else
                  CoteCard(cote: crashCote(_crash!)),
              ],
              if (_apple != null) ...[
                const SizedBox(height: 16),
                CoteCard(cote: appleCote(_apple!)),
                if (_picks != null) ...[const SizedBox(height: 12), ApplePathCard(rows: s.rows, path: _picks!)],
              ],
              if (_mines != null) ...[
                const SizedBox(height: 16),
                ModeSelector(
                  title: 'Nombre de mines',
                  labels: [for (final m in minesChoices(_mines!.cells, s.minesConfig.mines)) '$m mine${m > 1 ? 's' : ''}'],
                  selected: minesChoices(_mines!.cells, s.minesConfig.mines).indexOf(_mines!.mines),
                  recommended: minesChoices(_mines!.cells, s.minesConfig.mines).indexOf(s.minesConfig.mines),
                  onSelect: (i) => _chooseMines(minesChoices(_mines!.cells, s.minesConfig.mines)[i]),
                ),
                const SizedBox(height: 12),
                CoteCard(
                  cote: mult(_mines!.multiplier(minesCotePicks(_mines!))),
                  detail:
                      '${_mines!.mines} mine${_mines!.mines > 1 ? 's' : ''} • '
                      '${minesCotePicks(_mines!)} case${minesCotePicks(_mines!) > 1 ? 's' : ''} • passe environ '
                      '${(_mines!.survival(minesCotePicks(_mines!)) * 100).round()} fois sur 100',
                ),
                if (_picks != null) ...[
                  const SizedBox(height: 12),
                  MinesPicksCard(cells: _mines!.cells, picks: _picks!),
                ],
              ],
            ],
            if (!widget.detailed && !_running && _odds != null && _betIndex != null && _betIndex! < oddsBets(_odds!).length) ...[
              const SizedBox(height: 16),
              if (oddsBets(_odds!).length > 1) ...[
                ModeSelector(
                  title: 'Votre mode de jeu',
                  labels: [for (final b in oddsBets(_odds!)) '${b.label} • ${mult(b.multiplier)}'],
                  selected: _betIndex!,
                  recommended: () {
                    final best = oddsCoteBet(oddsBets(_odds!));
                    return best == null ? null : oddsBets(_odds!).indexOf(best);
                  }(),
                  onSelect: (i) => _chooseBet(_odds!, i),
                ),
                const SizedBox(height: 12),
              ],
              CoteCard(
                cote: mult(oddsBets(_odds!)[_betIndex!].multiplier),
                detail: '${oddsBets(_odds!)[_betIndex!].label} • passe environ '
                    '${(oddsBets(_odds!)[_betIndex!].probability * 100).round()} fois sur 100',
              ),
              if (_play != null) ...[const SizedBox(height: 12), PlayPlanCard(plan: _play!)],
            ],
            if (widget.detailed && _odds != null && !_running) ...[
              const SizedBox(height: 16),
              OddsResultView(config: _odds!),
            ],
            if (widget.detailed && _mines != null && !_running) ...[
              const SizedBox(height: 16),
              MinesResultView(config: _mines!),
            ],
            if (widget.detailed && _crash != null && !_running) ...[
              const SizedBox(height: 16),
              CrashResultView(analysis: _crash!, at: _at!),
            ],
            if (widget.detailed && _apple != null && !_running) ...[
              const SizedBox(height: 16),
              AppleResultView(analysis: _apple!, at: _at!),
            ],
            if (widget.detailed) ...[const SizedBox(height: 16), _HistoryCard(stream: _history)],
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------ cote conseillée (membres)

/// Seuil de prudence : la cote affichée est atteinte au moins 8 fois sur 10.
const coteSafety = 0.80;

/// Jeux Crash : la plus haute cible dont P(M ≥ x) = RTP / x reste ≥ [coteSafety].
String crashCote(CrashAnalysis a) {
  final ts = [...a.config.targets]..sort();
  if (ts.isEmpty) return mult(a.config.mainTarget);
  var best = ts.first;
  for (final t in ts) {
    if (a.config.survival(t) >= coteSafety) best = t;
  }
  return mult(best);
}

/// Apple of Fortune : la rangée la plus haute dont la chance cumulée d'y arriver
/// reste ≥ [coteSafety] ; on affiche son multiplicateur (ou son numéro s'il
/// n'est pas renseigné).
String appleCote(AppleAnalysis a) {
  if (a.theory.isEmpty) return '—';
  var best = a.theory.first;
  for (final r in a.theory) {
    if (r.cumulativeSurvival >= coteSafety) best = r;
  }
  return best.rules.multiplier > 0 ? mult(best.rules.multiplier) : 'Rangée ${best.row}';
}

/// Apple of Fortune : numéro de la rangée où encaisser (celle de [appleCote]).
int appleStopRow(AppleAnalysis a) {
  if (a.theory.isEmpty) return 0;
  var best = a.theory.first;
  for (final r in a.theory) {
    if (r.cumulativeSurvival >= coteSafety) best = r;
  }
  return best.row;
}

/// Tirage unique : parmi les paris gagnants au moins [coteSafety], celui au
/// plus fort multiplicateur ; à défaut, le pari le plus probable.
OddsBet? oddsCoteBet(List<OddsBet> bets) {
  if (bets.isEmpty) return null;
  final safe = bets.where((b) => b.probability >= coteSafety).toList();
  if (safe.isNotEmpty) return safe.reduce((a, b) => b.multiplier > a.multiplier ? b : a);
  return bets.reduce((a, b) => b.probability > a.probability ? b : a);
}

/// Mines : le plus grand nombre de cases dont la chance de survie reste ≥ [coteSafety].
int minesCotePicks(MinesConfig c) {
  var best = 1;
  for (var k = 1; k <= c.maxPicks; k++) {
    if (c.survival(k) >= coteSafety) best = k;
  }
  return best;
}

/// Carte « Cote N23 » : une seule valeur, en grand.
class CoteCard extends StatelessWidget {
  final String cote;

  /// Réglage indispensable pour jouer la cote (ex. « 3 mines • 1 case »).
  final String? detail;

  const CoteCard({super.key, required this.cote, this.detail});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(colors: [_orange, Color(0xFFFF3D57)]),
          boxShadow: const [BoxShadow(color: Color(0x40FF3D57), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: Column(
          children: [
            const Text(
              'COTE N23',
              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 13),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                cote,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 56, height: 1.1),
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ éléments

class _LaunchCard extends StatelessWidget {
  final CasinoEngine engine;
  final bool running;
  final bool detailed;
  final VoidCallback onRun;

  const _LaunchCard({required this.engine, required this.running, required this.detailed, required this.onRun});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF241433), Color(0xFF1A1A2E)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x33241433), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.functions_rounded, color: Color(0xFFFFB066)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Analyse mathématique N23',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
          if (detailed) ...[
            const SizedBox(height: 8),
            Text(switch (engine) {
              CasinoEngine.crash =>
                'Probabilités de chaque multiplicateur, risques, distribution des parties '
                    'observées, tests d\'indépendance et modèle validé sur des données futures.',
              CasinoEngine.mines =>
                'Probabilité de survivre à chaque case découverte, risque conditionnel du '
                    'clic suivant et multiplicateur théorique.',
              CasinoEngine.odds => 'Probabilité, multiplicateur, espérance et volatilité de chaque pari.',
              _ =>
                'Risque de chaque case, chances d\'atteindre chaque rangée, et contrôle statistique '
                    'du placement des pommes observé.',
            }, style: const TextStyle(color: Colors.white70, height: 1.4, fontSize: 13.5)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(colors: [_orange, Color(0xFFFF3D57)]),
              ),
              child: TextButton.icon(
                onPressed: running ? null : onRun,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white70,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_graph_rounded),
                label: Text(
                  running ? 'Calcul en cours…' : 'Lancer l\'analyse',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _InfoCard({required this.icon, required this.text, this.color = AppColors.textGrey});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
        ],
      ),
    );
  }
}

/// Carte blanche avec titre, qui apparaît en glissant (délai = rang).
class Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final int order;

  const Section({super.key, required this.title, required this.icon, required this.child, this.order = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + 120 * order),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: _violet),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Ligne « test statistique » : verdict, explication, p-valeur.
class TestRow extends StatelessWidget {
  final String name, detail;
  final bool ok;
  final String? p;

  const TestRow({super.key, required this.name, required this.detail, required this.ok, this.p});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded, color: ok ? _ok : _warn, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(detail, style: const TextStyle(color: Color(0xFF4B5563), fontSize: 13, height: 1.35)),
              ],
            ),
          ),
          if (p != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text('p = $p', style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  final String algorithm;
  final int n;
  final DateTime at;
  final String unit;

  const _Meta({required this.algorithm, required this.n, required this.at, this.unit = 'parties'});

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData i, String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 14, color: Colors.white70),
          const SizedBox(width: 5),
          Flexible(
            child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(Icons.memory_rounded, algorithm),
        chip(Icons.dataset_outlined, '$n $unit analysées'),
        chip(Icons.schedule_rounded, dateTime(at)),
      ],
    );
  }
}

// ------------------------------------------------------------ résultats Crash

class CrashResultView extends StatefulWidget {
  final CrashAnalysis analysis;
  final DateTime at;

  const CrashResultView({super.key, required this.analysis, required this.at});

  @override
  State<CrashResultView> createState() => _CrashResultViewState();
}

class _CrashResultViewState extends State<CrashResultView> {
  late double _mcTarget = widget.analysis.config.mainTarget;
  int _mcRounds = 50;

  @override
  Widget build(BuildContext context) {
    final a = widget.analysis;
    final c = a.config;
    final main = a.targets.where((t) => t.target == c.mainTarget).firstOrNull;
    final enough = a.n >= 30;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Verdict
        Section(
          order: 0,
          title: 'Prochaine partie',
          icon: Icons.insights_rounded,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [Color(0xFF2A1B47), Color(0xFF1A1A2E)]),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chance que le multiplicateur atteigne ${mult(c.mainTarget)}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: a.nextProbability),
                  duration: const Duration(milliseconds: 1100),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Text(
                    pct(v),
                    style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900),
                  ),
                ),
                if (main != null && enough)
                  Text(
                    'Observé sur vos données : ${pct(main.empirical)} (IC 95 % : ${pct(main.ci.low)} – ${pct(main.ci.high)})',
                    style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                  ),
                const SizedBox(height: 10),
                Text(
                  a.algorithm.startsWith('Régression')
                      ? 'Le modèle fait mieux que la référence sur des parties qu\'il n\'avait pas vues. '
                            'Résultat à surveiller : vérifiez-le sur de nouvelles parties.'
                      : (enough && !a.looksIndependent)
                      ? 'Un test signale une dépendance entre parties, mais le modèle ne fait pas mieux '
                            'que la référence : ce n\'est pas exploitable (souvent une erreur de saisie ou trop peu de données).'
                      : 'Chaque partie est un tirage indépendant : l\'historique ne permet pas de connaître la '
                            'prochaine. Cette probabilité est celle de la loi du jeu (RTP ${pct(c.rtp)}).',
                  style: const TextStyle(color: Colors.white, height: 1.4, fontSize: 13.5),
                ),
                const SizedBox(height: 12),
                _Meta(algorithm: a.algorithm, n: a.n, at: widget.at),
              ],
            ),
          ),
        ),

        // 2. Cibles
        Section(
          order: 1,
          title: 'Multiplicateurs cibles et risques',
          icon: Icons.track_changes_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth > 620 ? 3 : (box.maxWidth < 280 ? 1 : 2);
                  final w = (box.maxWidth - 10 * (cols - 1)) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final t in a.targets)
                        SizedBox(
                          width: w,
                          child: _TargetCard(t: t, showObserved: enough),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                'Espérance pour 1 misé : ${pct(c.rtp - 1)} quelle que soit la cible. '
                'Viser plus haut ne change pas la perte moyenne, seulement le risque.',
                style: const TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.35),
              ),
            ],
          ),
        ),

        // 3. Distribution
        if (a.n > 0)
          Section(
            order: 2,
            title: 'Distribution des multiplicateurs',
            icon: Icons.bar_chart_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DistributionChart(
                  bars: [
                    for (final b in a.buckets)
                      HistogramBar(
                        b.to.isInfinite ? '≥${num2(b.from, digits: 0)}' : '<${num2(b.to, digits: b.to < 2 ? 1 : 0)}',
                        b.observed / a.n,
                        b.theoretical,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                const Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    _Legend(color: _violet, text: 'Observé'),
                    _Legend(color: _orange, text: 'Loi théorique'),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Médiane ${mult(a.median)} • moyenne ${mult(a.mean)} • max ${mult(a.max)}. '
                  'RTP implicite au seuil ${mult(c.mainTarget)} : ${pct(a.impliedRtp)} '
                  '(IC 95 % ${pct(a.impliedRtpCi.low)} – ${pct(a.impliedRtpCi.high)}).',
                  style: const TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.35),
                ),
                if (a.fit != null)
                  TestRow(
                    name: 'Comparaison à la loi théorique (χ²)',
                    ok: a.matchesTheory,
                    p: pValue(a.fit!.p),
                    detail: a.matchesTheory
                        ? 'Les parties observées suivent la loi annoncée du jeu.'
                        : 'Écart avec la loi annoncée : RTP différent, erreurs de saisie ou parties sélectionnées.',
                  )
                else
                  const Text(
                    'Au moins 30 parties sont nécessaires pour comparer à la loi théorique.',
                    style: TextStyle(color: AppColors.textGrey, fontSize: 12.5),
                  ),
              ],
            ),
          ),

        // 4. Indépendance
        Section(
          order: 3,
          title: 'Les parties dépendent-elles des précédentes ?',
          icon: Icons.link_off_rounded,
          child: a.runs == null
              ? const Text(
                  'Au moins 20 parties sont nécessaires pour ces tests.',
                  style: TextStyle(color: AppColors.textGrey),
                )
              : Column(
                  children: [
                    TestRow(
                      name: 'Test des séries (runs)',
                      ok: a.runs!.p >= 0.05,
                      p: pValue(a.runs!.p),
                      detail:
                          '${a.runs!.runs} séries observées pour ${num2(a.runs!.expected, digits: 1)} attendues '
                          'si les parties sont indépendantes (seuil ${mult(c.mainTarget)}).',
                    ),
                    if (a.autocorr != null)
                      TestRow(
                        name: 'Autocorrélation des multiplicateurs',
                        ok: a.autocorr!.p >= 0.05,
                        p: pValue(a.autocorr!.p),
                        detail:
                            'Corrélation entre une partie et la suivante : ${num2(a.autocorr!.r, digits: 3)} '
                            '(0 = aucun lien).',
                      ),
                    if (a.markov != null)
                      TestRow(
                        name: 'Chaîne de Markov',
                        ok: a.markov!.p >= 0.05,
                        p: pValue(a.markov!.p),
                        detail:
                            'Après une partie ≥ ${mult(c.mainTarget)} : ${pct(a.markov!.pSuccessAfterSuccess)} ; '
                            'après une partie < ${mult(c.mainTarget)} : ${pct(a.markov!.pSuccessAfterFail)}.',
                      ),
                    TestRow(
                      name: 'Plus longue série sous ${mult(c.mainTarget)}',
                      ok: a.longestLosingStreak <= a.expectedLongestLosingStreak * 2 + 3,
                      detail:
                          '${a.longestLosingStreak} parties de suite, pour environ '
                          '${num2(a.expectedLongestLosingStreak, digits: 0)} attendues par le hasard (loi géométrique). '
                          'Une longue série ne rend pas la suivante plus probable.',
                    ),
                  ],
                ),
        ),

        // 5. Modèle
        Section(
          order: 4,
          title: 'Modèle prédictif et fiabilité',
          icon: Icons.science_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TestRow(
                name: a.predictiveEdge
                    ? 'Avantage prédictif détecté (à confirmer sur de nouvelles données)'
                    : 'Aucun modèle ne possède d\'avantage prédictif démontré',
                ok: !a.predictiveEdge,
                detail: a.predictiveEdge
                    ? 'Le modèle bat la référence sur des parties futures, sans surapprentissage, de façon stable.'
                    : 'Les parties sont des tirages indépendants : la probabilité affichée est celle de la loi du jeu.',
              ),
              if (a.model == null)
                Text(a.modelSkippedReason ?? '', style: const TextStyle(color: AppColors.textGrey))
              else
                _ModelView(m: a.model!, target: c.mainTarget),
              if (a.crossValidation != null)
                TestRow(
                  name: 'Validation croisée chronologique (${a.crossValidation!.folds} plis)',
                  ok: !a.crossValidation!.consistent,
                  detail:
                      'Gain moyen vs référence ${pct(a.crossValidation!.meanSkill)} '
                      '(± ${pct(a.crossValidation!.sdSkill)}), positif sur ${a.crossValidation!.positiveFolds} '
                      'pli(s) sur ${a.crossValidation!.folds}. Chaque pli apprend sur le passé et teste sur la suite.',
                ),
              if (a.drift != null)
                TestRow(
                  name: a.distributionStable
                      ? 'Distribution stable dans le temps'
                      : 'Changement de distribution détecté',
                  ok: a.distributionStable,
                  p: pValue(a.drift!.p),
                  detail:
                      'Kolmogorov-Smirnov entre la 1re et la 2e moitié des parties : D = ${num2(a.drift!.d, digits: 3)}. '
                      '${a.distributionStable ? '' : 'RTP, version du jeu ou collecte ont pu changer.'}',
                ),
            ],
          ),
        ),

        // 6. Monte-Carlo
        if (c.monteCarloEnabled)
          Section(
            order: 5,
            title: 'Simulation Monte-Carlo d\'une stratégie',
            icon: Icons.casino_outlined,
            child: _monteCarlo(c),
          ),

        // 7. Méthodes
        Section(order: 6, title: 'Méthodes et limites', icon: Icons.menu_book_outlined, child: const _CrashMethods()),
      ],
    );
  }

  Widget _monteCarlo(CrashConfig c) {
    final mc = simulateCrash(c, target: _mcTarget, rounds: _mcRounds, bankroll: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Mise de 1 à chaque partie, bankroll de départ de 20 mises, 5 000 simulations.',
          style: TextStyle(color: Color(0xFF4B5563), fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in c.targets)
              ChoiceChip(
                label: Text(mult(t)),
                selected: _mcTarget == t,
                onSelected: (_) => setState(() => _mcTarget = t),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final r in const [10, 50, 100, 200])
              ChoiceChip(
                label: Text('$r parties'),
                selected: _mcRounds == r,
                onSelected: (_) => setState(() => _mcRounds = r),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: 'Résultat moyen',
                value: '${num2(mc.meanProfit, digits: 1)} mises',
                bad: mc.meanProfit < 0,
              ),
            ),
            Expanded(
              child: _Stat(label: 'Finir gagnant', value: pct(mc.probProfit)),
            ),
            Expanded(
              child: _Stat(label: 'Bankroll épuisée', value: pct(mc.probRuin), bad: mc.probRuin > .05),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '90 % des simulations finissent entre ${num2(mc.p5, digits: 0)} et +${num2(mc.p95, digits: 0)} mises. '
          'Espérance exacte sans limite de bankroll : ${num2(mc.exactMean, digits: 1)} mises '
          '(= parties × (RTP − 1)). Plus on joue, plus le résultat se rapproche de cette perte.',
          style: const TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.35),
        ),
      ],
    );
  }
}

class _TargetCard extends StatelessWidget {
  final TargetStat t;
  final bool showObserved;

  const _TargetCard({required this.t, required this.showObserved});

  @override
  Widget build(BuildContext context) {
    final color = riskColor(t.lossProbability);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .25)),
        color: color.withValues(alpha: .05),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(mult(t.target), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    pct(t.theoretical),
                    style: TextStyle(fontWeight: FontWeight.w800, color: color),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ProbabilityBar(value: t.theoretical, color: color, interval: showObserved ? t.ci : null),
          const SizedBox(height: 8),
          Text(
            riskLabel(t.lossProbability),
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
          ),
          Text('Perte de la mise : ${pct(t.lossProbability)}', style: const TextStyle(fontSize: 12)),
          if (showObserved)
            Text(
              'Observé : ${pct(t.empirical)} (${t.hits}/${t.n})${t.deviates ? ' ⚠' : ''}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
        ],
      ),
    );
  }
}

class _ModelView extends StatelessWidget {
  final ModelEvaluation m;
  final double target;

  const _ModelView({required this.m, required this.target});

  @override
  Widget build(BuildContext context) {
    final beats = m.beatsBaseline && !m.overfits;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Régression logistique : elle prédit « ≥ ${mult(target)} » à partir des 10 parties précédentes. '
          'Entraînée sur les ${m.trainSize} premières parties, testée sur les ${m.testSize} suivantes, jamais vues.',
          style: const TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.35),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Stat(label: 'Brier modèle', value: num2(m.modelBrier, digits: 4)),
            ),
            Expanded(
              child: _Stat(label: 'Brier référence', value: num2(m.baselineBrier, digits: 4)),
            ),
            Expanded(
              child: _Stat(label: 'Brier loi du jeu', value: num2(m.theoryBrier, digits: 4)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _Stat(label: 'Log Loss modèle', value: num2(m.modelLogLoss, digits: 4)),
            ),
            Expanded(
              child: _Stat(label: 'Log Loss référence', value: num2(m.baselineLogLoss, digits: 4)),
            ),
            Expanded(
              child: _Stat(label: 'Gain vs référence', value: pct(m.skill), bad: m.skill <= 0),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TestRow(
          name: beats ? 'Le modèle fait mieux que la référence' : 'Le modèle ne fait pas mieux que la référence',
          ok: !beats,
          p: pValue(m.pValue),
          detail: beats
              ? 'Écart significatif sur des parties futures. À confirmer sur de nouvelles données avant de s\'y fier.'
              : 'Sur les parties qu\'il n\'avait pas vues, il ne prévoit pas mieux qu\'une probabilité constante : '
                    'aucune information exploitable dans l\'historique.',
        ),
        if (m.overfits)
          TestRow(
            name: 'Surapprentissage détecté',
            ok: false,
            detail:
                'Brier ${num2(m.trainBrier, digits: 4)} sur le passé contre ${num2(m.modelBrier, digits: 4)} '
                'sur le futur : le modèle a appris du bruit.',
          ),
        const SizedBox(height: 10),
        const Text('Courbe de calibration (données de test)', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        CalibrationChart(points: m.calibration),
        const Text(
          'Points proches de la diagonale = probabilités annoncées fiables.',
          style: TextStyle(color: AppColors.textGrey, fontSize: 12),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final bool bad;

  const _Stat({required this.label, required this.value, this.bad = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(color: const Color(0xFFF5F3FF), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: bad ? const Color(0xFFDC2626) : AppColors.textDark,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;

  const _Legend({required this.color, required this.text});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: 5),
      Flexible(child: Text(text, style: const TextStyle(fontSize: 12))),
    ],
  );
}

class _CrashMethods extends StatelessWidget {
  const _CrashMethods();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.45);
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '• Loi du jeu : P(M ≥ x) = RTP / x. Espérance pour 1 misé = RTP − 1, la même pour toutes les cibles.',
          style: style,
        ),
        Text(
          '• Fréquences observées : intervalle de confiance de Wilson à 95 %, test binomial exact contre RTP / x.',
          style: style,
        ),
        Text('• Distribution : test du χ² d\'adéquation par classes de multiplicateurs.', style: style),
        Text(
          '• Indépendance : test des séries de Wald-Wolfowitz, autocorrélation de ln M, chaîne de Markov à 2 états (χ²).',
          style: style,
        ),
        Text(
          '• Modèle : régression logistique pénalisée (L2), séparation chronologique 70 / 30, Brier Score, Log Loss, '
          'calibration, comparaison à une probabilité constante et test apparié.',
          style: style,
        ),
        Text('• Monte-Carlo : 5 000 trajectoires, graine fixe (résultat reproductible).', style: style),
        SizedBox(height: 6),
        Text(
          'Limites : ces jeux utilisent un générateur aléatoire indépendant. Aucune méthode ne peut connaître la '
          'prochaine partie, et aucun gain n\'est garanti. Les données sont saisies par l\'équipe N23 à partir de '
          'parties réellement observées.',
          style: TextStyle(fontSize: 12.5, height: 1.45, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ résultats Apple of Fortune

class AppleResultView extends StatelessWidget {
  final AppleAnalysis analysis;
  final DateTime at;

  const AppleResultView({super.key, required this.analysis, required this.at});

  @override
  Widget build(BuildContext context) {
    final a = analysis;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          order: 0,
          title: 'Verdict',
          icon: Icons.insights_rounded,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [Color(0xFF2A1B47), Color(0xFF1A1A2E)]),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Toutes les cases d\'une rangée ont le même risque',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                ),
                const SizedBox(height: 8),
                Text(
                  a.observed.isEmpty
                      ? 'Le placement des pommes est aléatoire et indépendant de votre choix : aucune case n\'est '
                            'plus sûre qu\'une autre. Ci-dessous, le risque exact de chaque rangée.'
                      : a.looksFair
                      ? 'Les parties observées confirment un placement uniforme et sans répétition : le passé '
                            'ne permet pas de savoir où sera la prochaine pomme pourrie.'
                      : 'Un écart est détecté sur une rangée. Avec peu de données, c\'est souvent le hasard ou '
                            'une erreur de saisie : cela ne désigne pas une case gagnante.',
                  style: const TextStyle(color: Colors.white, height: 1.4, fontSize: 13.5),
                ),
                const SizedBox(height: 12),
                _Meta(algorithm: 'Loi uniforme + χ² + test de répétition', n: a.n, at: at, unit: 'observations'),
              ],
            ),
          ),
        ),
        Section(
          order: 1,
          title: 'Risque par rangée',
          icon: Icons.stairs_outlined,
          child: Column(
            children: [
              for (final r in a.theory.reversed) _RowTheoryTile(r: r),
              const SizedBox(height: 6),
              const Text(
                'Chance d\'arriver = probabilité de passer toutes les rangées jusqu\'à celle-ci. '
                'Espérance = chance × multiplicateur − 1 (pour 1 misé).',
                style: TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.35),
              ),
            ],
          ),
        ),
        if (a.observed.isNotEmpty)
          Section(
            order: 2,
            title: 'Contrôle des parties observées',
            icon: Icons.fact_check_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final r in a.observed) _RowObservedTile(r: r)],
            ),
          ),
        const Section(
          order: 3,
          title: 'Méthodes et limites',
          icon: Icons.menu_book_outlined,
          child: Text(
            '• Risque d\'une case = cases perdantes / cases de la rangée (L / C), identique pour toutes les cases.\n'
            '• Chance d\'atteindre la rangée k = produit des (C − L) / C des rangées 1 à k.\n'
            '• Uniformité : test du χ² sur la position des pommes perdantes, avec correction de Bonferroni.\n'
            '• Répétition : nombre de positions perdantes communes entre deux parties consécutives, comparé à la loi '
            'hypergéométrique (L² / C en moyenne).\n'
            'Limites : le placement est tiré au hasard à chaque partie ; les résultats passés ne permettent pas de '
            'connaître la prochaine case. Aucun gain n\'est garanti.',
            style: TextStyle(color: Color(0xFF4B5563), fontSize: 12.5, height: 1.45),
          ),
        ),
      ],
    );
  }
}

class _RowTheoryTile extends StatelessWidget {
  final RowTheory r;

  const _RowTheoryTile({required this.r});

  @override
  Widget build(BuildContext context) {
    final risk = r.rules.risk;
    final color = riskColor(risk);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
            child: Text(
              '${r.row}',
              style: TextStyle(fontWeight: FontWeight.w900, color: color),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    // Une pastille par case : toutes ont le même risque.
                    for (var i = 0; i < r.rules.cells; i++)
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(color: color.withValues(alpha: .35), shape: BoxShape.circle),
                      ),
                    Text(
                      '${pct(risk, digits: 0)} par case',
                      style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ProbabilityBar(value: r.cumulativeSurvival, color: _violet),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Arriver ${pct(r.cumulativeSurvival)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                if (r.rules.multiplier > 0)
                  Text(
                    '${mult(r.rules.multiplier)} • ${pct(r.expectedValue)}',
                    style: TextStyle(fontSize: 11.5, color: r.expectedValue < 0 ? const Color(0xFFDC2626) : _ok),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RowObservedTile extends StatelessWidget {
  final RowObserved r;

  const _RowObservedTile({required this.r});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Rangée ${r.row} — ${r.n} observations', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final c in r.cells)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      children: [
                        Text('Case ${c.cell}', style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                        const SizedBox(height: 4),
                        ProbabilityBar(value: c.frequency, color: _violet, interval: c.ci),
                        const SizedBox(height: 4),
                        Text(
                          pct(c.frequency, digits: 0),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          Text(
            'Attendu pour chaque case : ${pct(r.cells.first.expected, digits: 0)}.',
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
          if (r.uniformity == null)
            Text(
              'Au moins $minObservationsPerRow observations sont nécessaires pour tester cette rangée.',
              style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
            )
          else
            TestRow(
              name: 'Uniformité (χ², Bonferroni)',
              ok: r.uniformLooksOk,
              p: pValue(r.adjustedP),
              detail: r.uniformLooksOk
                  ? 'Aucune case n\'est perdante plus souvent que les autres.'
                  : 'Écart significatif : vérifier la saisie et collecter plus de parties.',
            ),
          if (r.pairs >= 10)
            TestRow(
              name: 'Répétition d\'une partie à l\'autre',
              ok: r.noRepeatEffect,
              p: pValue(r.repeatP),
              detail:
                  '${num2(r.meanOverlap)} case(s) perdante(s) en commun en moyenne, '
                  '${num2(r.expectedOverlap)} attendue(s) par le hasard.',
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ historique

class _HistoryCard extends StatelessWidget {
  final Stream<List<CasinoAnalysisLog>> stream;

  const _HistoryCard({required this.stream});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CasinoAnalysisLog>>(
      stream: stream,
      builder: (context, snap) {
        final list = snap.data ?? const [];
        if (list.isEmpty) return const SizedBox.shrink();
        return Section(
          order: 7,
          title: 'Mes analyses',
          icon: Icons.history_rounded,
          child: Column(
            children: [
              for (final a in list)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_graph_rounded, color: _violet),
                  title: Text(dateTime(a.createdAt)),
                  subtitle: Text('${a.rounds} données • ${a.algorithm}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: a.engine == 'crash'
                      ? Text(
                          '${mult(a.target)} : ${pct(a.probability)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        )
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------ résultats Mines (admin)

class MinesResultView extends StatelessWidget {
  final MinesConfig config;

  const MinesResultView({super.key, required this.config});

  @override
  Widget build(BuildContext context) {
    final rows = minesTable(config);
    return Section(
      title: 'Loi exacte : ${config.cells} cases, ${config.mines} mine${config.mines > 1 ? 's' : ''}',
      icon: Icons.grid_on_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'P(k) = C(N − m, k) / C(N, k). Multiplicateur = RTP / P(k), espérance = RTP − 1 = '
            '${pct(config.rtp - 1)} par mise, quel que soit k.',
            style: const TextStyle(color: AppColors.textGrey, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 36,
              columns: const [
                DataColumn(label: Text('Cases')),
                DataColumn(label: Text('Survie')),
                DataColumn(label: Text('Multiplicateur')),
                DataColumn(label: Text('Écart-type')),
              ],
              rows: [
                for (final r in rows.take(15))
                  DataRow(
                    cells: [
                      DataCell(Text('${r.picks}')),
                      DataCell(Text(pct(r.survival))),
                      DataCell(Text(mult(r.multiplier))),
                      DataCell(Text(num2(r.sd))),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ résultats tirage unique (admin)

class OddsResultView extends StatelessWidget {
  final OddsConfig config;

  const OddsResultView({super.key, required this.config});

  @override
  Widget build(BuildContext context) {
    final bets = oddsBets(config);
    final range = wheelRtpRange(config);
    return Section(
      title: switch (config.kind) {
        OddsKind.dice => 'Dice : probabilités selon le seuil',
        OddsKind.coinflip => 'Coinflip : un lancer et les séries',
        OddsKind.colors => 'Roue de couleurs : paiements et RTP',
        OddsKind.thimbles => 'Thimbles : ${config.cups} gobelets',
        OddsKind.custom => 'Paris du jeu : probabilités et RTP',
      },
      icon: Icons.donut_large_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            config.kind == OddsKind.colors || config.kind == OddsKind.custom
                ? '${config.kind == OddsKind.colors ? 'P = cases / total ; ' : ''}E = P × multiplicateur − 1. '
                      'RTP par pari : ${range == null ? '—' : '${pct(range.min)} à ${pct(range.max)}'}.'
                : 'Multiplicateur théorique = RTP / P (RTP ${pct(config.rtp)}) : comparez-le à celui affiché par le '
                      'jeu. Espérance ${pct(config.rtp - 1)} par mise, pour tous les paris.',
            style: const TextStyle(color: AppColors.textGrey, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 36,
              columns: const [
                DataColumn(label: Text('Pari')),
                DataColumn(label: Text('Probabilité')),
                DataColumn(label: Text('Multiplicateur')),
                DataColumn(label: Text('Espérance')),
                DataColumn(label: Text('Écart-type')),
              ],
              rows: [
                for (final b in bets)
                  DataRow(
                    cells: [
                      DataCell(Text(b.label)),
                      DataCell(Text(pct(b.probability, digits: 2))),
                      DataCell(Text(mult(b.multiplier))),
                      DataCell(Text(pct(b.expectedValue))),
                      DataCell(Text(num2(b.sd))),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
