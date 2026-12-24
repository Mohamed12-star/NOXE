import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../casino_math/anomaly.dart';
import '../casino_math/odds_engine.dart';
import '../casino_math/value_status.dart';
import '../casino_math/provably_fair.dart';
import '../casino_math/simulation_lab.dart';
import '../casino_math/strategy_lab.dart';
import '../casino_math/version.dart';
import '../services/casino_data_repository.dart';
import '../theme/app_theme.dart';
import 'casino_analysis_view.dart';
import 'casino_charts.dart';

/// Laboratoire mathématique d'un jeu (admin) : qualité des données,
/// simulations, comparateur de stratégies et vérificateur Provably Fair.
class CasinoLabView extends StatelessWidget {
  final String gameKey;
  final CasinoGameSettings settings;

  const CasinoLabView({super.key, required this.gameKey, required this.settings});

  @override
  Widget build(BuildContext context) {
    final e = settings.engine;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Algorithmes v$casinoEngineVersion',
          textAlign: TextAlign.end,
          style: const TextStyle(color: AppColors.textGrey, fontSize: 12),
        ),
        const SizedBox(height: 6),
        if (e == CasinoEngine.none)
          const _Note('Choisissez d\'abord un moteur dans « Réglages ».')
        else ...[
          if (e == CasinoEngine.crash || e == CasinoEngine.apple) _QualitySection(gameKey: gameKey, settings: settings),
          if (!settings.rulesReady)
            const _Note('Saisissez les règles du jeu dans « Réglages » pour lancer des simulations.')
          else ...[
            if (settings.rulesStatus.index >= ValueStatus.estimated.index)
              _Note('Règles : ${settings.rulesStatus.label}. Les simulations vérifient la cohérence des formules '
                  'SOUS CETTE HYPOTHÈSE ; elles ne décrivent pas forcément le jeu réel.'),
            _SimulationSection(gameKey: gameKey, settings: settings),
          ],
          if (e == CasinoEngine.crash) _StrategySection(gameKey: gameKey, settings: settings),
        ],
        _FairnessSection(crashRtp: e == CasinoEngine.crash ? settings.rtp : null),
      ],
    );
  }
}

String intFr(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
String signed(double v, {int digits = 2}) => '${v >= 0 ? '+' : ''}${num2(v, digits: digits)}';

class _Note extends StatelessWidget {
  final String text;

  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Text(text, style: const TextStyle(color: AppColors.textGrey, height: 1.4)),
  );
}

/// Bandeau qui distingue les résultats simulés des parties réelles.
class _SourceBadge extends StatelessWidget {
  final bool simulated;

  const _SourceBadge({required this.simulated});

  @override
  Widget build(BuildContext context) {
    final c = simulated ? const Color(0xFF7C4DFF) : const Color(0xFF16A34A);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
        child: Text(
          simulated ? 'SIMULATION : données générées par la loi du jeu' : 'DONNÉES RÉELLES : parties observées',
          style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 11.5),
        ),
      ),
    );
  }
}

class _Choices<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  const _Choices({required this.values, required this.selected, required this.label, required this.onSelected});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final v in values)
        ChoiceChip(label: Text(label(v)), selected: v == selected, onSelected: (_) => onSelected(v)),
    ],
  );
}

class _RunButton extends StatelessWidget {
  final bool running;
  final String label;
  final VoidCallback onPressed;

  const _RunButton({required this.running, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: ElevatedButton.icon(
      onPressed: running ? null : onPressed,
      icon: running
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.play_arrow_rounded),
      label: Text(running ? 'Calcul en cours…' : label),
    ),
  );
}

/// Tableau compact à défilement horizontal.
class _Table extends StatelessWidget {
  final List<String> header;
  final List<List<String>> rows;

  const _Table({required this.header, required this.rows});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: DataTable(
      headingRowHeight: 36,
      dataRowMinHeight: 30,
      dataRowMaxHeight: 36,
      columnSpacing: 18,
      columns: [for (final h in header) DataColumn(label: Text(h, style: const TextStyle(fontSize: 12.5)))],
      rows: [
        for (final r in rows)
          DataRow(cells: [for (final c in r) DataCell(Text(c, style: const TextStyle(fontSize: 12.5)))]),
      ],
    ),
  );
}

// ------------------------------------------------------------ qualité des données

class _QualitySection extends StatefulWidget {
  final String gameKey;
  final CasinoGameSettings settings;

  const _QualitySection({required this.gameKey, required this.settings});

  @override
  State<_QualitySection> createState() => _QualitySectionState();
}

class _QualitySectionState extends State<_QualitySection> {
  bool _running = false;
  DataQualityReport? _report;
  String? _error;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final rounds = await casinoData.loadRounds(widget.gameKey);
      final s = widget.settings;
      final r = s.engine == CasinoEngine.crash
          ? crashDataQuality(
              [for (final x in rounds) x.multiplier],
              rtp: s.rtp,
              mainTarget: s.mainTarget,
              maxMultiplier: s.maxMultiplier,
            )
          : appleDataQuality([for (final x in rounds) (row: x.row, losing: x.losing)], s.rows);
      setState(() => _report = r);
    } catch (e) {
      setState(() => _error = 'Lecture impossible : $e');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    return Section(
      title: 'Qualité des données et anomalies',
      icon: Icons.health_and_safety_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SourceBadge(simulated: false),
          const SizedBox(height: 8),
          const Text(
            'Données manquantes, valeurs incohérentes, doubles imports, puis tests de la distribution '
            '(corrigés de Bonferroni). Une anomalie ne rend pas la prochaine partie prévisible.',
            style: TextStyle(color: AppColors.textGrey, fontSize: 13, height: 1.4),
          ),
          if (r != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('${intFr(r.records)} enregistrements')),
                Chip(label: Text('Exploitables : ${pct(r.completeness)}')),
                if (r.statTests > 0) Chip(label: Text('${r.statTests} tests, seuil ${pValue(r.alpha)}')),
              ],
            ),
            if (r.clean)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('Aucune anomalie détectée.', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            for (final a in r.anomalies) _AnomalyTile(a),
          ],
          if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.fail)),
          _RunButton(running: _running, label: 'Contrôler les données', onPressed: _run),
        ],
      ),
    );
  }
}

class _AnomalyTile extends StatelessWidget {
  final Anomaly a;

  const _AnomalyTile(this.a);

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (a.level) {
      AnomalyLevel.alert => (Icons.error_outline_rounded, const Color(0xFFDC2626)),
      AnomalyLevel.warning => (Icons.warning_amber_rounded, const Color(0xFFE8590C)),
      AnomalyLevel.info => (Icons.check_circle_outline_rounded, const Color(0xFF16A34A)),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  a.pValue == null ? a.indicator : '${a.indicator} • p = ${pValue(a.pValue!)}',
                  style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                Text(a.explanation, style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ laboratoire de simulation

const _sizes = [10000, 100000, 1000000, 5000000];

class _SimulationSection extends StatefulWidget {
  final CasinoGameSettings settings;

  final String gameKey;

  const _SimulationSection({required this.gameKey, required this.settings});

  @override
  State<_SimulationSection> createState() => _SimulationSectionState();
}

class _SimulationSectionState extends State<_SimulationSection> {
  int _n = 100000;
  late double _target = widget.settings.mainTarget;
  int _step = 1;
  int _bet = 0;
  final _seed = TextEditingController(text: '23');
  bool _running = false;
  CrashLabResult? _crash;
  StepLabResult? _steps;

  CasinoGameSettings get s => widget.settings;

  int get _maxStep => switch (s.engine) {
    CasinoEngine.apple => s.rows.length,
    CasinoEngine.mines => s.minesConfig.maxPicks.clamp(1, 12),
    _ => 1,
  };

  @override
  void dispose() {
    _seed.dispose();
    super.dispose();
  }

  List<OddsBet> get _bets => oddsBets(s.oddsConfig);

  Future<void> _run() async {
    final seed = int.tryParse(_seed.text.trim()) ?? 23;
    setState(() => _running = true);
    try {
      int ms;
      if (s.engine == CasinoEngine.crash) {
        final r = await compute(
          runCrashLab,
          CrashLabParams(
            rtp: s.rtp,
            targets: s.targets,
            n: _n,
            strategyTarget: _target,
            cap: s.maxMultiplier ?? 1e6,
            seed: seed,
          ),
        );
        ms = r.elapsedMs;
        setState(() => _crash = r);
      } else {
        final StepLabResult r;
        if (s.engine == CasinoEngine.apple) {
          r = await compute(runAppleLab, AppleLabParams(rows: s.rows, stopAt: _step, n: _n, seed: seed));
        } else if (s.engine == CasinoEngine.mines) {
          r = await compute(runMinesLab, MinesLabParams(config: s.minesConfig, picks: _step, n: _n, seed: seed));
        } else {
          final b = _bets[_bet.clamp(0, _bets.length - 1)];
          r = await compute(
            runOddsLab,
            OddsLabParams(probability: b.probability, multiplier: b.multiplier, n: _n, seed: seed),
          );
        }
        ms = r.elapsedMs;
        setState(() => _steps = r);
      }
      // Compteurs du tableau de bord (sans bloquer l'affichage).
      casinoData.recordLabRun(widget.gameKey, _n, ms).ignore();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final crash = s.engine == CasinoEngine.crash;
    return Section(
      title: 'Laboratoire de simulation',
      icon: Icons.science_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SourceBadge(simulated: true),
          const SizedBox(height: 10),
          const Text('Nombre de simulations', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _Choices<int>(values: _sizes, selected: _n, label: intFr, onSelected: (v) => setState(() => _n = v)),
          const SizedBox(height: 10),
          Text(switch (s.engine) {
            CasinoEngine.crash => 'Encaissement étudié',
            CasinoEngine.apple => 'Encaisser après la rangée',
            CasinoEngine.odds => 'Pari étudié',
            _ => 'Cases découvertes',
          }, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (s.engine == CasinoEngine.odds)
            _Choices<int>(
              values: [for (var i = 0; i < _bets.length; i++) i],
              selected: _bet.clamp(0, _bets.length - 1),
              label: (i) => _bets[i].label,
              onSelected: (v) => setState(() => _bet = v),
            )
          else if (crash)
            _Choices<double>(
              values: s.targets,
              selected: _target,
              label: mult,
              onSelected: (v) => setState(() => _target = v),
            )
          else
            _Choices<int>(
              values: [for (var i = 1; i <= _maxStep; i++) i],
              selected: _step.clamp(1, _maxStep),
              label: (v) => '$v',
              onSelected: (v) => setState(() => _step = v),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: 200,
            child: TextField(
              controller: _seed,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Graine aléatoire',
                helperText: 'Même graine = même résultat',
                isDense: true,
              ),
            ),
          ),
          _RunButton(running: _running, label: 'Lancer ${intFr(_n)} simulations', onPressed: _run),
          if (!_running && crash && _crash != null) CrashLabResultView(_crash!),
          if (!_running && !crash && _steps != null)
            StepLabResultView(_steps!, apple: s.engine == CasinoEngine.apple, single: s.engine == CasinoEngine.odds),
        ],
      ),
    );
  }
}

class CrashLabResultView extends StatelessWidget {
  final CrashLabResult r;

  const CrashLabResultView(this.r, {super.key});

  @override
  Widget build(BuildContext context) {
    final total = r.params.n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Text(
          '${intFr(total)} parties simulées en ${intFr(r.elapsedMs)} ms (graine fixe : résultat reproductible).',
          style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        const Text('Distribution des multiplicateurs', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        DistributionChart(
          bars: [
            for (final b in r.buckets)
              HistogramBar(
                b.to.isInfinite ? '≥${num2(b.from, digits: 0)}' : '<${num2(b.to, digits: b.to < 2 ? 1 : 0)}',
                b.count / total,
                b.theory,
              ),
          ],
        ),
        Text(
          'χ² = ${num2(r.fit.stat)} (ddl ${r.fit.df}), p = ${pValue(r.fit.p)} : '
          '${r.fit.p >= 0.05 ? 'la simulation suit la loi théorique.' : 'écart (vérifier le générateur).'}',
          style: const TextStyle(fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        const Text('Fréquence de dépassement', style: TextStyle(fontWeight: FontWeight.w800)),
        _Table(
          header: const ['Cible', 'Simulé', 'IC 95 %', 'Théorie', 'z'],
          rows: [
            for (final t in r.targets)
              [
                mult(t.target),
                pct(t.freq, digits: 2),
                '${pct(t.ci.low, digits: 2)} – ${pct(t.ci.high, digits: 2)}',
                pct(t.theory, digits: 2),
                '${signed(t.z)} ${t.theoryInsideCi ? '✓' : '✗'}',
              ],
          ],
        ),
        const SizedBox(height: 12),
        const Text('Quantiles du multiplicateur', style: TextStyle(fontWeight: FontWeight.w800)),
        _Table(
          header: const ['Quantile', 'Simulé', 'Théorie'],
          rows: [
            for (final q in r.quantiles) ['${(q.q * 100).round()} %', mult(q.simulated), mult(q.theory)],
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Encaisser à ${mult(r.params.strategyTarget)}, mise 1',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        _Table(
          header: const ['Indicateur', 'Simulé', 'Théorie', 'Écart'],
          rows: [
            [
              'Espérance / mise',
              signed(r.meanReturn, digits: 4),
              signed(r.theoryMeanReturn, digits: 4),
              signed(r.meanReturn - r.theoryMeanReturn, digits: 4),
            ],
            [
              'IC 95 % espérance',
              '${signed(r.meanReturnCi.low, digits: 4)} ; ${signed(r.meanReturnCi.high, digits: 4)}',
              '',
              '',
            ],
            ['Écart-type', num2(r.sdReturn, digits: 3), num2(r.theorySdReturn, digits: 3), ''],
            [
              'Variance',
              num2(r.sdReturn * r.sdReturn, digits: 3),
              num2(r.theorySdReturn * r.theorySdReturn, digits: 3),
              '',
            ],
            ['RTP', pct(r.simulatedRtp, digits: 2), pct(r.theoryRtp, digits: 2), ''],
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'La variance du multiplicateur lui-même est infinie (queue en 1/x) : on mesure donc la '
          'volatilité du gain d\'une stratégie, qui est finie : σ² = x²·p·(1 − p).',
          style: TextStyle(color: AppColors.textGrey, fontSize: 12.5, height: 1.35),
        ),
      ],
    );
  }
}

class StepLabResultView extends StatelessWidget {
  final StepLabResult r;
  final bool apple;

  /// Tirage unique : une seule étape (« gagné »).
  final bool single;

  const StepLabResultView(this.r, {super.key, required this.apple, this.single = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Text(
          '${intFr(r.n)} parties simulées en ${intFr(r.elapsedMs)} ms (graine fixe).',
          style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5),
        ),
        _Table(
          header: [
            single ? 'Issue' : (apple ? 'Rangée' : 'Case'),
            single ? 'Gain simulé' : 'Atteinte simulée',
            'IC 95 %',
            'Théorie',
          ],
          rows: [
            for (final s in r.steps)
              [
                single ? 'Gagné' : '${s.step}',
                pct(s.freq, digits: 2),
                '${pct(s.ci.low, digits: 2)} – ${pct(s.ci.high, digits: 2)}',
                pct(s.theory, digits: 2),
              ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          r.multiplier > 0 ? 'Encaisser à ${mult(r.multiplier)}, mise 1' : 'Multiplicateur non renseigné',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        if (r.multiplier > 0)
          _Table(
            header: const ['Indicateur', 'Simulé', 'Théorie', 'Écart'],
            rows: [
              [
                'Espérance / mise',
                signed(r.meanReturn, digits: 4),
                signed(r.theoryMeanReturn, digits: 4),
                signed(r.meanReturn - r.theoryMeanReturn, digits: 4),
              ],
              [
                'IC 95 %',
                '${signed(r.meanReturnCi.low, digits: 4)} ; ${signed(r.meanReturnCi.high, digits: 4)}',
                '',
                '',
              ],
              ['Écart-type', num2(r.sdReturn, digits: 3), num2(r.theorySdReturn, digits: 3), ''],
              ['RTP', pct(r.simulatedRtp, digits: 2), pct(r.theoryRtp, digits: 2), ''],
            ],
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ comparateur de stratégies

class StrategyJob {
  final List<StrategySpec> specs;
  final double rtp, cap;
  final List<double> history;
  final int paths;

  const StrategyJob(this.specs, this.rtp, this.cap, this.history, this.paths);
}

class StrategyRow {
  final StrategyReport simulated;
  final StrategyReport? historical;

  const StrategyRow(this.simulated, this.historical);
}

List<StrategyRow> runStrategyJob(StrategyJob j) => [
  for (final s in j.specs)
    StrategyRow(
      simulateStrategy(s, rtp: j.rtp, paths: j.paths, cap: j.cap),
      backtestStrategy(j.history, s, rtp: j.rtp),
    ),
];

class _StrategySection extends StatefulWidget {
  final String gameKey;
  final CasinoGameSettings settings;

  const _StrategySection({required this.gameKey, required this.settings});

  @override
  State<_StrategySection> createState() => _StrategySectionState();
}

class _StrategySectionState extends State<_StrategySection> {
  int _rounds = 100;
  double _bankroll = 50;
  bool _stopLoss = false;
  bool _running = false;
  List<StrategyRow>? _rows;
  int _history = 0;

  Future<void> _run() async {
    setState(() => _running = true);
    try {
      final s = widget.settings;
      final rounds = await casinoData.loadRounds(widget.gameKey);
      final history = [
        for (final r in rounds)
          if (r.multiplier != null && r.multiplier! >= 1) r.multiplier!,
      ];
      final specs = [
        for (final t in s.targets)
          StrategySpec(target: t, rounds: _rounds, bankroll: _bankroll, stopLoss: _stopLoss ? _bankroll / 2 : null),
      ];
      final rows = await compute(runStrategyJob, StrategyJob(specs, s.rtp, s.maxMultiplier ?? 1e6, history, 2000));
      setState(() {
        _rows = rows;
        _history = history.length;
      });
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Section(
      title: 'Comparateur de stratégies de sortie',
      icon: Icons.compare_arrows_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Mise fixe de 1, encaissement automatique à chaque cible. Aucune progression de mise '
            '(martingale…) : elle ne change pas l\'espérance et augmente le risque de ruine.',
            style: TextStyle(color: AppColors.textGrey, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 10),
          const Text('Parties par session', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _Choices<int>(
            values: const [50, 100, 500],
            selected: _rounds,
            label: (v) => '$v',
            onSelected: (v) => setState(() => _rounds = v),
          ),
          const SizedBox(height: 10),
          const Text('Bankroll de départ (mises)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _Choices<double>(
            values: const [20, 50, 100],
            selected: _bankroll,
            label: (v) => num2(v, digits: 0),
            onSelected: (v) => setState(() => _bankroll = v),
          ),
          Row(
            children: [
              const Expanded(child: Text('Stop-loss à la moitié de la bankroll')),
              Switch(value: _stopLoss, onChanged: (v) => setState(() => _stopLoss = v)),
            ],
          ),
          _RunButton(running: _running, label: 'Comparer les cibles', onPressed: _run),
          if (!_running && rows != null) ...[
            const SizedBox(height: 14),
            const _SourceBadge(simulated: true),
            const SizedBox(height: 4),
            Text(
              '${intFr(rows.first.simulated.scenarios)} sessions simulées par cible.',
              style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5),
            ),
            _strategyTable([for (final r in rows) r.simulated]),
            const SizedBox(height: 12),
            const _SourceBadge(simulated: false),
            const SizedBox(height: 4),
            if (rows.first.historical == null)
              Text(
                'Historique insuffisant : ${intFr(_history)} parties enregistrées, il en faut au moins $_rounds '
                'pour rejouer une session.',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5),
              )
            else ...[
              Text(
                '${intFr(rows.first.historical!.scenarios)} session(s) rejouée(s) sur ${intFr(_history)} parties '
                'réelles (tranches consécutives, ordre conservé).',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5),
              ),
              _strategyTable([for (final r in rows) r.historical!]),
            ],
            const SizedBox(height: 8),
            Text(
              'Espérance théorique identique pour toutes les cibles : $_rounds × (RTP − 1) = '
              '${signed(_rounds * (widget.settings.rtp - 1))} mises par session. La cible ne change que la '
              'dispersion et le risque. Aucune stratégie n\'est gagnante sur la durée.',
              style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }

  Widget _strategyTable(List<StrategyReport> reports) => _Table(
    header: const ['Cible', 'Théorie E', 'Mesuré E', 'σ', 'P(perte)', 'Ruine', 'Drawdown moy.', 'Drawdown 95 %'],
    rows: [
      for (final r in reports)
        [
          mult(r.spec.target),
          signed(r.theoryMean, digits: 1),
          signed(r.meanProfit, digits: 1),
          num2(r.sdProfit, digits: 1),
          pct(r.probLoss),
          pct(r.probRuin),
          num2(r.meanDrawdown, digits: 1),
          num2(r.p95Drawdown, digits: 1),
        ],
    ],
  );
}

// ------------------------------------------------------------ vérificateur Provably Fair

class _FairnessSection extends StatefulWidget {
  /// RTP utilisé par les modèles génériques Crash (null : jeu non Crash).
  final double? crashRtp;

  const _FairnessSection({this.crashRtp});

  @override
  State<_FairnessSection> createState() => _FairnessSectionState();
}

class _FairnessSectionState extends State<_FairnessSection> {
  final _server = TextEditingController();
  final _serverHash = TextEditingController();
  final _clients = TextEditingController();
  final _combined = TextEditingController();
  final _shown = TextEditingController();
  FairnessReport? _report;
  List<CrashModelResult> _models = const [];

  @override
  void dispose() {
    for (final c in [_server, _serverHash, _clients, _combined, _shown]) {
      c.dispose();
    }
    super.dispose();
  }

  void _verify() {
    if (_server.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Collez la graine serveur révélée.')));
      return;
    }
    setState(() {
      _report = verifyFairness(
        serverSeed: _server.text,
        publishedServerHash: _serverHash.text,
        clientSeeds: _clients.text.split('\n'),
        publishedCombinedHash: _combined.text,
      );
      final rtp = widget.crashRtp;
      _models = rtp == null
          ? const []
          : crashModels(
              serverSeed: _server.text,
              clientSeeds: _clients.text.split('\n'),
              combinedHash: _combined.text,
              rtp: rtp,
              shownMultiplier: double.tryParse(_shown.text.trim().replaceAll(',', '.').replaceAll('x', '')),
            );
    });
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String l, {String? h}) => InputDecoration(
      labelText: l,
      helperText: h,
      helperMaxLines: 2,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
    final r = _report;
    return Section(
      title: 'Vérificateur Provably Fair',
      icon: Icons.verified_user_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Recopiez, depuis l\'historique d\'une partie TERMINÉE, la graine serveur révélée et les empreintes '
            'affichées par le jeu. Le vérificateur contrôle que la graine correspond à l\'empreinte publiée avant '
            'la partie. La formule officielle « empreinte → multiplicateur » n\'étant publiée par aucun éditeur '
            'consulté, des MODÈLES GÉNÉRIQUES (HYPOTHÈSE) recalculent le multiplicateur pour comparaison.',
            style: TextStyle(color: AppColors.textGrey, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 10),
          TextField(controller: _server, decoration: deco('Graine serveur révélée')),
          const SizedBox(height: 10),
          TextField(
            controller: _serverHash,
            decoration: deco('Empreinte publiée de la graine serveur', h: 'SHA-256 (64 caractères) ou SHA-512 (128)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _clients,
            minLines: 1,
            maxLines: 4,
            decoration: deco('Graines client (une par ligne, dans l\'ordre du jeu)'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _combined, decoration: deco('Empreinte combinée affichée (SHA-512, facultatif)')),
          if (widget.crashRtp != null) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _shown,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: deco('Multiplicateur affiché pour cette partie (facultatif)', h: 'Ex. 2,37'),
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ElevatedButton.icon(
              onPressed: _verify,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Vérifier'),
            ),
          ),
          if (r != null) ...[
            const SizedBox(height: 12),
            Text(
              switch (r.verified) {
                true => 'Vérifié : la graine correspond à l\'empreinte publiée.',
                false => 'ÉCHEC : la graine ne correspond pas à l\'empreinte publiée.',
                null => 'Aucune empreinte à comparer : empreintes calculées ci-dessous.',
              },
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: switch (r.verified) {
                  true => const Color(0xFF16A34A),
                  false => const Color(0xFFDC2626),
                  null => AppColors.textDark,
                },
              ),
            ),
            for (final c in r.checks)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          c.matches == null
                              ? Icons.remove_circle_outline
                              : (c.matches! ? Icons.check_circle_rounded : Icons.cancel_rounded),
                          size: 18,
                          color: c.matches == null
                              ? AppColors.textGrey
                              : (c.matches! ? const Color(0xFF16A34A) : const Color(0xFFDC2626)),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(c.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: 'Copier',
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () => Clipboard.setData(ClipboardData(text: c.computed)),
                        ),
                      ],
                    ),
                    SelectableText(c.computed, style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5)),
                  ],
                ),
              ),
            if (_models.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('Modèles génériques Crash (HYPOTHÈSE)', style: TextStyle(fontWeight: FontWeight.w800)),
              Text(
                'M = ⌊100·RTP / (1 − U)⌋ / 100, U = 52 premiers bits de l\'empreinte, RTP ${pct(widget.crashRtp!, digits: 2)}. '
                'Un modèle qui coïncide sur plusieurs parties est compatible avec le jeu ; un seul accord ne prouve rien.',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12, height: 1.35),
              ),
              for (final m in _models)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(
                        m.matches == null
                            ? Icons.remove_circle_outline
                            : (m.matches! ? Icons.check_circle_rounded : Icons.cancel_rounded),
                        size: 18,
                        color: m.matches == null
                            ? AppColors.textGrey
                            : (m.matches! ? const Color(0xFF16A34A) : const Color(0xFFDC2626)),
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(m.name, style: const TextStyle(fontSize: 12.5))),
                      Text(m.multiplier.isNaN ? '—' : mult(m.multiplier),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
