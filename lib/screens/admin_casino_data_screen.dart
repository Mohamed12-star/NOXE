import 'package:flutter/material.dart';

import '../casino_math/apple_engine.dart';
import '../casino_math/crash_engine.dart';
import '../casino_math/odds_engine.dart';
import '../casino_math/stats.dart';
import '../casino_math/value_status.dart';
import '../services/casino_data_repository.dart';
import '../services/casino_repository.dart';
import '../services/casino_validation.dart';
import '../theme/app_theme.dart';
import '../widgets/casino_analysis_view.dart';
import '../widgets/casino_lab_view.dart';
import '../widgets/casino_sheet_view.dart';

/// Admin : données réellement observées, réglages du moteur et aperçu de
/// l'analyse d'un jeu chez un bookmaker.
class AdminCasinoDataScreen extends StatelessWidget {
  final CasinoBookmaker bookmaker;
  final CasinoGame game;

  const AdminCasinoDataScreen({super.key, required this.bookmaker, required this.game});

  @override
  Widget build(BuildContext context) {
    final key = casinoGameKey(bookmaker.name, game.name);
    return StreamBuilder<CasinoGameSettings>(
      stream: casinoData.settings(key, game.name),
      builder: (context, snap) {
        final s = snap.data;
        return DefaultTabController(
          length: 5,
          child: Scaffold(
            backgroundColor: AppColors.screenBackground,
            appBar: AppBar(
              backgroundColor: AppColors.screenBackground,
              elevation: 0,
              title: Text('${game.name} • ${bookmaker.name}', style: AppTextStyles.leagueName.copyWith(fontSize: 16)),
              bottom: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'Fiche'),
                  Tab(text: 'Données'),
                  Tab(text: 'Réglages'),
                  Tab(text: 'Analyse'),
                  Tab(text: 'Labo'),
                ],
              ),
            ),
            body: s == null
                ? Center(
                    child: snap.hasError
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text('Lecture refusée : publiez les règles Firestore du Casino.\n${snap.error}'),
                          )
                        : const CircularProgressIndicator(),
                  )
                : TabBarView(
                    children: [
                      GameSheetView(gameKey: key, gameName: game.name, bookmaker: bookmaker.name, settings: s),
                      _DataTab(gameKey: key, settings: s),
                      _SettingsTab(gameKey: key, gameName: game.name, settings: s),
                      ListView(
                        padding: const EdgeInsets.all(16),
                        children: [CasinoAnalysisPanel(bookmaker: bookmaker, game: game, detailed: true)],
                      ),
                      CasinoLabView(gameKey: key, settings: s),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------ données

class _DataTab extends StatefulWidget {
  final String gameKey;
  final CasinoGameSettings settings;

  const _DataTab({required this.gameKey, required this.settings});

  @override
  State<_DataTab> createState() => _DataTabState();
}

class _DataTabState extends State<_DataTab> {
  final _input = TextEditingController();
  late Future<int> _count = casinoData.roundCount(widget.gameKey);
  bool _saving = false;

  bool get _apple => widget.settings.engine == CasinoEngine.apple;

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _import() async {
    final s = widget.settings;
    if (s.engine == CasinoEngine.none) return _snack('Choisissez d\'abord le moteur dans « Réglages ».');
    if (_apple && s.rows.isEmpty) return _snack('Renseignez d\'abord les règles de la grille dans « Réglages ».');
    final List<Map<String, dynamic>> docs;
    final List<String> rejected;
    if (_apple) {
      final r = parseAppleObservations(_input.text, s.rows);
      docs = [
        for (final o in r.values) {'row': o.row, 'losing': o.losingCells},
      ];
      rejected = r.rejected;
    } else {
      final r = parseMultipliers(_input.text);
      docs = [
        for (final v in r.values) {'v': v},
      ];
      rejected = r.rejected;
    }
    if (docs.isEmpty) return _snack('Aucune donnée valide trouvée.');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Ajouter ${docs.length} ${_apple ? 'observations' : 'parties'} ?'),
        content: Text(
          'Ordre : la première ligne est la plus ancienne, la dernière la plus récente.'
          '${rejected.isEmpty ? '' : '\n\n${rejected.length} élément(s) ignoré(s) : ${rejected.take(8).join(', ')}'
                    '${rejected.length > 8 ? '…' : ''}'}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Ajouter')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      await casinoData.addRounds(widget.gameKey, docs);
      _input.clear();
      setState(() => _count = casinoData.roundCount(widget.gameKey));
      _snack('${docs.length} ajouté(s).');
    } catch (e) {
      _snack('Enregistrement refusé : $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text('Effacer TOUTES les données de ce jeu ? Cette action est définitive.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Tout effacer')),
        ],
      ),
    );
    if (ok != true) return;
    await casinoData.clearRounds(widget.gameKey);
    setState(() => _count = casinoData.roundCount(widget.gameKey));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FutureBuilder<int>(
          future: _count,
          builder: (context, snap) => Text(
            snap.hasData ? '${snap.data} ${_apple ? 'observations' : 'parties'} enregistrées' : 'Comptage…',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _apple
              ? 'Une observation par ligne : « rangée : cases perdantes ». Ex. « 1 : 3 » = rangée 1, la case 3 '
                    'était perdante ; « 7 : 1 4 » = rangée 7, cases 1 et 4. Cases numérotées de gauche à droite.'
              : 'Collez les multiplicateurs relevés dans le jeu, de la plus ancienne partie à la plus récente : '
                    'un par ligne ou séparés par des espaces (1.23, 2,05 ou 4.10x). Pour un fichier CSV, collez son '
                    'contenu : la dernière colonne de chaque ligne est lue.',
          style: const TextStyle(color: Color(0xFF4B5563), height: 1.4, fontSize: 13),
        ),
        const SizedBox(height: 4),
        const Text(
          'Uniquement des parties réellement observées : jamais de valeurs inventées.',
          style: TextStyle(color: AppColors.fail, fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _input,
          minLines: 5,
          maxLines: 12,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: _apple ? '1 : 3\n2 : 5\n5 : 2 4' : '1.45\n2.30\n1.00\n12.85',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _saving ? null : _import,
                icon: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.upload_rounded),
                label: const Text('Ajouter / importer'),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: _clear, child: const Text('Tout effacer')),
          ],
        ),
        const SizedBox(height: 18),
        const Text('Dernières données (appui long pour supprimer)', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        StreamBuilder<List<CasinoRound>>(
          stream: casinoData.latestRounds(widget.gameKey),
          builder: (context, snap) {
            final list = snap.data ?? const [];
            if (list.isEmpty) return const Text('Aucune donnée.', style: TextStyle(color: AppColors.textGrey));
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in list)
                  GestureDetector(
                    onLongPress: () async {
                      await casinoData.deleteRound(widget.gameKey, r.id);
                      setState(() => _count = casinoData.roundCount(widget.gameKey));
                    },
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(r.multiplier != null ? mult(r.multiplier!) : 'R${r.row} : ${r.losing.join(' ')}'),
                      backgroundColor: r.multiplier != null && r.multiplier! >= 2
                          ? const Color(0xFFE8F5E9)
                          : const Color(0xFFFFF3E0),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ réglages

class _SettingsTab extends StatefulWidget {
  final String gameKey, gameName;
  final CasinoGameSettings settings;

  const _SettingsTab({required this.gameKey, required this.gameName, required this.settings});

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late CasinoEngine _engine = widget.settings.engine;
  late bool _enabled = widget.settings.enabled;
  late bool _logistic = widget.settings.logistic;
  late bool _markov = widget.settings.markov;
  late bool _monteCarlo = widget.settings.monteCarlo;
  late final _rtp = TextEditingController(text: num2(widget.settings.rtp * 100, digits: 2));
  late final _targets = TextEditingController(text: widget.settings.targets.map(num2).join(' '));
  late final _main = TextEditingController(text: num2(widget.settings.mainTarget));
  late final _max = TextEditingController(
    text: widget.settings.maxMultiplier == null ? '' : num2(widget.settings.maxMultiplier!, digits: 0),
  );
  late final _cells = TextEditingController(text: '${widget.settings.cells}');
  late final _mines = TextEditingController(text: '${widget.settings.mines}');
  late RtpOrigin _rtpOrigin = widget.settings.rtpOrigin;
  late ValueStatus _rulesStatus = widget.settings.rulesStatus;
  late String _rulesNote = widget.settings.rulesNote;
  late bool _hypMembers = widget.settings.hypothesesForMembers;
  bool _estimating = false;

  /// Remet les règles provisoires de N23 (HYPOTHÈSE) dans les champs.
  void _restoreHypothesis() {
    final rtp = (_num(_rtp.text) ?? widget.settings.rtp * 100) / 100;
    final h = hypothesisForEngine(sheetForGame(widget.gameName), _engine, _oddsKind, rtp);
    setState(() {
      _rows.text = h.rows.map((r) => '${r.cells} ${r.losing} ${num2(r.multiplier)}').join('\n');
      _colors.text = h.colors.map((c) => '${c.name} ${c.slots} ${num2(c.multiplier)}').join('\n');
      _bets.text =
          h.bets.map((b) => '${b.label} ${num2(b.probability * 100, digits: 2)} ${num2(b.multiplier)}').join('\n');
      _cups.text = '${h.cups}';
      _rulesStatus = h.status;
      _rulesNote = h.justification;
    });
  }

  /// RTP ESTIMÉ à partir des parties enregistrées (Crash).
  Future<void> _estimateRtp() async {
    setState(() => _estimating = true);
    try {
      final rounds = await casinoData.loadRounds(widget.gameKey);
      final e = estimateCrashRtp([
        for (final r in rounds)
          if (r.multiplier != null) r.multiplier!,
      ]);
      if (!mounted) return;
      if (e == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Il faut au moins 200 parties enregistrées pour estimer le RTP.')),
        );
        return;
      }
      setState(() {
        _rtp.text = num2(e.rtp * 100, digits: 2);
        _rtpOrigin = RtpOrigin.estimated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('RTP ESTIMÉ sur ${e.n} parties : ${pct(e.rtp, digits: 2)} '
              '(IC 95 % : ${pct(e.low, digits: 1)} – ${pct(e.high, digits: 1)}). Enregistrez pour l\'utiliser.'),
        ),
      );
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Estimation impossible : $err')));
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }
  late OddsKind _oddsKind = widget.settings.oddsKind;
  late final _cups = TextEditingController(text: '${widget.settings.cups}');
  late final _colors = TextEditingController(
    text: widget.settings.colors.map((c) => '${c.name} ${c.slots} ${num2(c.multiplier)}').join('\n'),
  );
  late final _bets = TextEditingController(
    text: widget.settings.customBets
        .map((b) => '${b.label} ${num2(b.probability * 100, digits: 2)} ${num2(b.multiplier)}')
        .join('\n'),
  );
  late final _rows = TextEditingController(
    text: widget.settings.rows
        .map((r) => '${r.cells} ${r.losing}${r.multiplier > 0 ? ' ${num2(r.multiplier)}' : ''}')
        .join('\n'),
  );

  double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.').replaceAll('%', ''));

  Future<void> _save() async {
    String? error;
    final rtp = _num(_rtp.text);
    final targets =
        _targets.text
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .map(_num)
            .whereType<double>()
            .where((v) => v > 1)
            .toSet()
            .toList()
          ..sort();
    final main = _num(_main.text);
    final maxM = _max.text.trim().isEmpty ? null : _num(_max.text);
    final cells = int.tryParse(_cells.text.trim()) ?? 0, mines = int.tryParse(_mines.text.trim()) ?? 0;
    final rows = <AppleRow>[];
    for (final line in _rows.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
      final p = line.split(RegExp(r'[\s;]+'));
      final cells = int.tryParse(p.first), losing = p.length > 1 ? int.tryParse(p[1]) : null;
      final m = p.length > 2 ? _num(p[2]) ?? 0 : 0.0;
      final row = AppleRow(cells: cells ?? 0, losing: losing ?? 0, multiplier: m);
      if (!row.valid) error = 'Ligne de grille invalide : « $line »';
      rows.add(row);
    }
    if (rtp == null || rtp < 50 || rtp >= 100) error = 'RTP invalide (ex. 97).';
    if (targets.isEmpty) error = 'Indiquez au moins une cible supérieure à 1.';
    if (main == null || main <= 1) error = 'Cible principale invalide (ex. 2).';
    if (_engine == CasinoEngine.apple && rows.isEmpty) error = 'Renseignez les rangées de la grille.';
    if (maxM != null && maxM <= 1) error = 'Multiplicateur maximal invalide (laisser vide si inconnu).';
    if (_engine == CasinoEngine.mines && (cells < 2 || mines < 1 || mines >= cells)) {
      error = 'Grille Mines invalide : il faut au moins 1 mine et moins de mines que de cases.';
    }
    final cups = int.tryParse(_cups.text.trim()) ?? 0;
    final colors = _oddsKind == OddsKind.colors ? parseColors(_colors.text) : const <ColorSlot>[];
    if (_engine == CasinoEngine.odds && _oddsKind == OddsKind.thimbles && cups < 2) {
      error = 'Nombre de gobelets invalide (au moins 2).';
    }
    if (_engine == CasinoEngine.odds && _oddsKind == OddsKind.colors && (colors == null || colors.isEmpty)) {
      error = 'Roue invalide : une couleur par ligne, « nom cases multiplicateur » (ex. « Rouge 7 2 »).';
    }
    final bets = _oddsKind == OddsKind.custom ? parseCustomBets(_bets.text) : const <OddsBet>[];
    if (_engine == CasinoEngine.odds && _oddsKind == OddsKind.custom && (bets == null || bets.isEmpty)) {
      error = 'Paris invalides : un pari par ligne, « nom  probabilité%  multiplicateur » (ex. « Tir 40 2,4 »).';
    }
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final next = CasinoGameSettings(
        engine: _engine,
        enabled: _enabled,
        rtp: rtp! / 100,
        rtpOrigin: _rtpOrigin,
        targets: targets.contains(main) ? targets : ([...targets, main!]..sort()),
        mainTarget: main!,
        rows: rows,
        logistic: _logistic,
        markov: _markov,
        monteCarlo: _monteCarlo,
        maxMultiplier: maxM,
        cells: cells < 2 ? 25 : cells,
        mines: mines < 1 ? 3 : mines,
        oddsKind: _oddsKind,
        cups: cups < 2 ? 3 : cups,
        colors: colors ?? const [],
        customBets: bets ?? const [],
        rulesStatus: _rulesStatus,
        rulesNote: _rulesStatus.confirmed ? '' : _rulesNote,
        hypothesesForMembers: _hypMembers,
      );
    final issues = validateSettings(next, sheetForGame(widget.gameName));
    if (hasBlockingIssue(issues)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(issues.firstWhere((i) => i.level == IssueLevel.error).message)),
      );
      return;
    }
    try {
      await casinoData.saveSettings(widget.gameKey, next, previous: widget.settings);
      final warnings = issues.where((i) => i.level == IssueLevel.warning).length;
      if (mounted && warnings > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Réglages enregistrés, avec $warnings avertissement(s) : voir l\'onglet Fiche.')),
        );
        return;
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Réglages enregistrés.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement refusé : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label, {String? helper}) => InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 3,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<CasinoEngine>(
          initialValue: _engine,
          isExpanded: true,
          decoration: deco('Moteur mathématique'),
          items: const [
            DropdownMenuItem(value: CasinoEngine.crash, child: Text('Crash (multiplicateur)')),
            DropdownMenuItem(value: CasinoEngine.apple, child: Text('Grille par rangées (Apple of Fortune)')),
            DropdownMenuItem(value: CasinoEngine.mines, child: Text('Mines (grille à mines cachées)')),
            DropdownMenuItem(value: CasinoEngine.odds, child: Text('Paris à tirage unique (Dice, Double, Penalty…)', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: CasinoEngine.none, child: Text('Aucun')),
          ],
          onChanged: (v) => setState(() => _engine = v ?? CasinoEngine.none),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Analyse proposée aux membres'),
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        if (_engine == CasinoEngine.odds) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<OddsKind>(
            initialValue: _oddsKind,
            isExpanded: true,
            decoration: deco('Type de jeu'),
            items: const [
              DropdownMenuItem(value: OddsKind.dice, child: Text('Dice (seuil sur 100)')),
              DropdownMenuItem(value: OddsKind.coinflip, child: Text('Coinflip (pile ou face)')),
              DropdownMenuItem(value: OddsKind.colors, child: Text('Double / Colors (roue de couleurs)')),
              DropdownMenuItem(value: OddsKind.thimbles, child: Text('Thimbles (gobelets)')),
              DropdownMenuItem(value: OddsKind.custom, child: Text('Paris personnalisés (Penalty…)')),
            ],
            onChanged: (v) => setState(() => _oddsKind = v ?? OddsKind.dice),
          ),
          if (_oddsKind == OddsKind.thimbles) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _cups,
              keyboardType: TextInputType.number,
              decoration: deco('Nombre de gobelets', helper: 'Tel qu\'affiché dans le jeu (ex. 3).'),
            ),
          ],
          if (_oddsKind == OddsKind.colors) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _colors,
              minLines: 3,
              maxLines: 10,
              decoration: deco(
                'Composition de la roue (une couleur par ligne)',
                helper: 'Format : « nom  cases  multiplicateur », ex. « Rouge 7 2 », « Vert 1 14 ». '
                    'Recopiez la roue et les paiements affichés par le jeu : le RTP est calculé.',
              ),
            ),
          ],
          if (_oddsKind == OddsKind.custom) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _bets,
              minLines: 3,
              maxLines: 12,
              decoration: deco(
                'Paris du jeu (un par ligne)',
                helper: 'Format : « nom  probabilité%  multiplicateur », ex. « Tir gauche 40 2,4 ». Recopiez la '
                    'probabilité et le paiement affichés par le jeu : le RTP de chaque pari est calculé.',
              ),
            ),
            if (sheetForGame(widget.gameName).officialMultipliers.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.auto_fix_high_rounded),
                label: const Text('Pré-remplir (hypothèse : même RTP pour chaque pari)'),
                onPressed: () {
                  final sheet = sheetForGame(widget.gameName);
                  final rtp = (_num(_rtp.text) ?? (sheet.rtp ?? assumedRtp) * 100) / 100;
                  setState(() {
                    _bets.text = betsAssumingConstantRtp(rtp, sheet.officialMultipliers)
                        .map((b) => '${b.label} ${num2(b.probability * 100, digits: 2)} ${num2(b.multiplier)}')
                        .join('\n');
                  });
                },
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Multiplicateurs officiels de l\'éditeur, probabilités p = RTP / m calculées par HYPOTHÈSE : '
                  'l\'éditeur ne publie pas la probabilité de chaque pari. Remplacez-les par celles du jeu si '
                  'elles sont affichées.',
                  style: TextStyle(color: Color(0xFFE8590C), fontSize: 12),
                ),
              ),
            ],
          ],
        ],
        if (_engine == CasinoEngine.crash ||
            _engine == CasinoEngine.mines ||
            (_engine == CasinoEngine.odds && _oddsKind != OddsKind.colors)) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _rtp,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: deco(
              'RTP annoncé par l\'éditeur (%)',
              helper:
                  'Taux de redistribution officiel du jeu, à recopier depuis sa fiche. Crash : P(M ≥ x) = RTP / x. '
                  'Mines : multiplicateur = RTP / P(survie).',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<RtpOrigin>(
            initialValue: _rtpOrigin,
            decoration: deco('Origine du RTP', helper: 'Affichée dans la fiche technique et le tableau de bord.'),
            items: const [
              DropdownMenuItem(value: RtpOrigin.admin, child: Text('Relevé dans le jeu chez ce bookmaker')),
              DropdownMenuItem(value: RtpOrigin.publisher, child: Text('Page officielle de l\'éditeur')),
              DropdownMenuItem(value: RtpOrigin.estimated, child: Text('Estimé sur les parties observées')),
              DropdownMenuItem(value: RtpOrigin.assumption, child: Text('Hypothèse (non vérifié)')),
            ],
            onChanged: (v) => setState(() => _rtpOrigin = v ?? RtpOrigin.assumption),
          ),
        ],
        if (_engine == CasinoEngine.mines) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cells,
                  keyboardType: TextInputType.number,
                  decoration: deco('Cases de la grille', helper: 'Ex. 25 (grille 5 × 5)'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _mines,
                  keyboardType: TextInputType.number,
                  decoration: deco('Mines analysées', helper: 'Nombre choisi par le joueur'),
                ),
              ),
            ],
          ),
        ],
        if (_engine == CasinoEngine.crash) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _max,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: deco(
              'Multiplicateur maximal officiel (facultatif)',
              helper: 'Sert au contrôle des données et plafonne les simulations. Laisser vide si inconnu.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _targets,
            decoration: deco('Cibles étudiées', helper: 'Séparées par des espaces, ex. 1.2 1.5 2 3 5 10'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _main,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: deco(
              'Cible principale',
              helper: 'Utilisée pour les tests d\'indépendance et le modèle (ex. 2).',
            ),
          ),
          const SizedBox(height: 8),
          const Text('Modèles', style: TextStyle(fontWeight: FontWeight.w800)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Régression logistique (validation chronologique)'),
            value: _logistic,
            onChanged: (v) => setState(() => _logistic = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Chaîne de Markov'),
            value: _markov,
            onChanged: (v) => setState(() => _markov = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Simulation Monte-Carlo'),
            value: _monteCarlo,
            onChanged: (v) => setState(() => _monteCarlo = v),
          ),
        ],
        if (_engine == CasinoEngine.apple) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _rows,
            minLines: 4,
            maxLines: 14,
            decoration: deco(
              'Règles de la grille (une rangée par ligne, de bas en haut)',
              helper:
                  'Format : « cases  perdantes  multiplicateur ». Ex. « 5 1 1.23 » = 5 cases dont 1 perdante, '
                  'multiplicateur affiché ×1,23. Recopiez exactement ce que montre le jeu.',
            ),
          ),
        ],
        if (_engine == CasinoEngine.crash) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _estimating ? null : _estimateRtp,
            icon: const Icon(Icons.query_stats_rounded),
            label: Text(_estimating ? 'Estimation…' : 'Estimer le RTP depuis les parties enregistrées'),
          ),
          const Text(
            'ESTIMÉE : RTP = 1,2 × fréquence observée de M ≥ ×1,2, avec intervalle de confiance. À n\'utiliser '
            'que si le RTP n\'est affiché nulle part.',
            style: TextStyle(color: AppColors.textGrey, fontSize: 12),
          ),
        ],
        if (_engine != CasinoEngine.none) ...[
          const SizedBox(height: 16),
          const Text('Statut des règles', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          DropdownButtonFormField<ValueStatus>(
            initialValue: _rulesStatus,
            isExpanded: true,
            decoration: deco('Statut des règles utilisées', helper: _rulesStatus.meaning),
            items: [
              for (final v in ValueStatus.values) DropdownMenuItem(value: v, child: Text(v.label)),
            ],
            onChanged: (v) => setState(() => _rulesStatus = v ?? ValueStatus.hypothesis),
          ),
          if (!_rulesStatus.confirmed && _rulesNote.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(_rulesNote, style: const TextStyle(color: Color(0xFFE8590C), fontSize: 12, height: 1.35)),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _restoreHypothesis,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Remettre les règles provisoires de N23'),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Expanded(
                child: Text('Proposer la cote aux membres même si les règles sont une HYPOTHÈSE'),
              ),
              Switch(value: _hypMembers, onChanged: (v) => setState(() => _hypMembers = v)),
            ],
          ),
        ],
        const SizedBox(height: 18),
        ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save_rounded), label: const Text('Enregistrer')),
        const SizedBox(height: 24),
        _SettingsHistory(gameKey: widget.gameKey),
      ],
    );
  }
}

// ------------------------------------------------------------ analyses et performances

/// Admin : toutes les analyses lancées et la performance réelle des
/// probabilités annoncées, mesurée sur les parties enregistrées ENSUITE.
class AdminCasinoAnalysesScreen extends StatelessWidget {
  const AdminCasinoAnalysesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      appBar: AppBar(
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
        title: Text('Analyses et performances', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
      ),
      body: StreamBuilder<List<CasinoAnalysisLog>>(
        stream: casinoData.allAnalyses(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(padding: const EdgeInsets.all(24), child: Text('Lecture refusée : ${snap.error}')),
            );
          }
          final list = snap.data;
          if (list == null) return const Center(child: CircularProgressIndicator());
          if (list.isEmpty) return const Center(child: Text('Aucune analyse pour le moment.'));
          final byGame = <String, List<CasinoAnalysisLog>>{};
          for (final a in list) {
            byGame.putIfAbsent(a.game, () => []).add(a);
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${list.length} analyses récentes • ${list.map((a) => a.uid).toSet().length} membres',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              for (final e in byGame.entries) _GamePerformance(gameKey: e.key, logs: e.value),
            ],
          );
        },
      ),
    );
  }
}

class _GamePerformance extends StatefulWidget {
  final String gameKey;
  final List<CasinoAnalysisLog> logs;

  const _GamePerformance({required this.gameKey, required this.logs});

  @override
  State<_GamePerformance> createState() => _GamePerformanceState();
}

class _GamePerformanceState extends State<_GamePerformance> {
  String? _result;
  bool _busy = false;

  /// Pour chaque analyse Crash : les 20 parties enregistrées après elle.
  /// On compare la probabilité annoncée aux issues réelles (Brier), et à la
  /// fréquence réelle observée sur ces parties.
  Future<void> _evaluate() async {
    setState(() => _busy = true);
    try {
      final rounds = await casinoData.loadRounds(widget.gameKey);
      final probs = <double>[], outcomes = <bool>[];
      for (final a in widget.logs.where((l) => l.engine == 'crash' && !l.probability.isNaN)) {
        final after = rounds.where((r) => r.at.isAfter(a.createdAt) && r.multiplier != null).take(20);
        for (final r in after) {
          probs.add(a.probability);
          outcomes.add(r.multiplier! >= a.target);
        }
      }
      if (probs.isEmpty) {
        _result =
            'Pas encore de parties enregistrées après ces analyses : la performance réelle sera mesurable '
            'quand de nouvelles parties seront ajoutées.';
      } else {
        final freq = outcomes.where((o) => o).length / outcomes.length;
        final ci = wilson(outcomes.where((o) => o).length, outcomes.length);
        _result =
            '${probs.length} issues réelles évaluées.\n'
            'Probabilité annoncée moyenne : ${pct(mean(probs))} • fréquence réelle : ${pct(freq)} '
            '(IC 95 % ${pct(ci.low)} – ${pct(ci.high)}).\n'
            'Brier : ${num2(brier(probs, outcomes), digits: 4)} '
            '(une probabilité p parfaitement calibrée donne p·(1 − p) = ${num2(mean(probs) * (1 - mean(probs)), digits: 4)}).';
      }
    } catch (e) {
      _result = 'Erreur : $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final logs = widget.logs;
    final first = logs.first;
    final beats = logs.where((l) => l.modelBeatsBaseline).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${first.gameName} • ${first.bookmaker}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text('${logs.length} analyses • dernière le ${dateTime(first.createdAt)} sur ${first.rounds} données'),
            Text(
              'Modèle meilleur que la référence : $beats fois sur ${logs.length}',
              style: TextStyle(color: beats == 0 ? AppColors.textGrey : const Color(0xFFE8590C)),
            ),
            if (first.engine == 'crash') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _evaluate,
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: Text(_busy ? 'Calcul…' : 'Mesurer la performance réelle'),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 6),
              Text(_result!, style: const TextStyle(fontSize: 12.5, height: 1.4)),
            ],
            const Divider(height: 20),
            for (final a in logs.take(5))
              Text(
                '${dateTime(a.createdAt)} • ${a.rounds} données • ${a.engine == 'crash' ? '${mult(a.target)} ${pct(a.probability)}' : 'grille'}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              ),
          ],
        ),
      ),
    );
  }
}


/// Historique des modifications des réglages (qui, quand, quoi).
class _SettingsHistory extends StatelessWidget {
  final String gameKey;

  const _SettingsHistory({required this.gameKey});

  static String _short(Object? v) {
    final t = v is double ? num2(v, digits: 4) : '$v';
    return t.length > 60 ? '${t.substring(0, 57)}…' : t;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SettingsChange>>(
      stream: casinoData.settingsHistory(gameKey),
      builder: (context, snap) {
        if (snap.hasError) {
          return const Text(
            'Historique illisible : publiez les règles Firestore (casino_games/…/history).',
            style: TextStyle(color: AppColors.textGrey, fontSize: 12),
          );
        }
        final list = snap.data;
        if (list == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Historique des modifications (${list.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            if (list.isEmpty)
              const Text('Aucune modification enregistrée.', style: TextStyle(color: AppColors.textGrey)),
            for (final c in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.at == null ? 'En cours…' : '${c.at!.day.toString().padLeft(2, '0')}/${c.at!.month.toString().padLeft(2, '0')}/${c.at!.year} ${c.at!.hour.toString().padLeft(2, '0')}:${c.at!.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                    if (c.changes.isEmpty)
                      const Text('Premier enregistrement', style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
                    for (final e in c.changes.entries)
                      Text(
                        '${e.key} : ${_short((e.value as Map?)?['from'])} → ${_short((e.value as Map?)?['to'])}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
