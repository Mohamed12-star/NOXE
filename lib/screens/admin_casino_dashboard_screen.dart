import 'package:flutter/material.dart';

import '../casino_math/game_catalog.dart';
import '../casino_math/value_status.dart';
import '../casino_math/version.dart';
import '../services/casino_data_repository.dart';
import '../services/casino_repository.dart';
import '../services/casino_validation.dart';
import '../theme/app_theme.dart';
import '../widgets/casino_analysis_view.dart';
import '../widgets/casino_sheet_view.dart';
import 'admin_casino_data_screen.dart';

/// Une ligne du tableau de bord : un jeu chez un bookmaker.
class DashboardEntry {
  final CasinoBookmaker bookmaker;
  final CasinoGame game;
  final GameSheet sheet;
  final CasinoGameSettings settings;

  const DashboardEntry(this.bookmaker, this.game, this.sheet, this.settings);

  String get key => casinoGameKey(bookmaker.name, game.name);

  /// Validation des paramètres (erreurs, avertissements, informations).
  List<SettingIssue> get issues => validateSettings(settings, sheet);

  /// État de configuration.
  String get configState {
    if (settings.engine == CasinoEngine.none) return 'Sans moteur';
    if (!settings.rulesReady) return 'Règles manquantes';
    if (settings.rulesAffectCote && !settings.rulesStatus.confirmed) return 'Règles : ${settings.rulesStatus.label}';
    if (!settings.configured) return 'Valeurs par défaut';
    return 'Configuré';
  }
}

/// Construit les lignes (fonction pure : testée sans Firestore).
List<DashboardEntry> buildDashboard(List<CasinoBookmaker> bookmakers, Map<String, Map<String, dynamic>> saved) => [
      for (final b in bookmakers)
        for (final g in b.games)
          DashboardEntry(
            b,
            g,
            sheetForGame(g.name),
            CasinoGameSettings.fromJson(saved[casinoGameKey(b.name, g.name)], g.name),
          ),
    ];

enum DashboardFilter { all, crash, grid, mines, odds, none, unverified, hypotheses, issues }

bool matchesFilter(DashboardEntry e, DashboardFilter f, String query) {
  final q = query.trim().toLowerCase();
  if (q.isNotEmpty && !'${e.game.name} ${e.bookmaker.name} ${e.sheet.publisher ?? ''}'.toLowerCase().contains(q)) {
    return false;
  }
  return switch (f) {
    DashboardFilter.all => true,
    DashboardFilter.crash => e.settings.engine == CasinoEngine.crash,
    DashboardFilter.grid => e.settings.engine == CasinoEngine.apple,
    DashboardFilter.mines => e.settings.engine == CasinoEngine.mines,
    DashboardFilter.odds => e.settings.engine == CasinoEngine.odds,
    DashboardFilter.none => e.settings.engine == CasinoEngine.none,
    DashboardFilter.unverified => e.settings.rtpStatus != ValueStatus.official,
    DashboardFilter.hypotheses =>
      e.settings.rtpStatus.index >= ValueStatus.hypothesis.index ||
          e.settings.rulesStatus.index >= ValueStatus.hypothesis.index,
    DashboardFilter.issues => e.issues.any((i) => i.level != IssueLevel.info),
  };
}

const _filterLabels = {
  DashboardFilter.all: 'Tous',
  DashboardFilter.crash: 'Crash',
  DashboardFilter.grid: 'Grilles',
  DashboardFilter.mines: 'Mines',
  DashboardFilter.odds: 'Tirage unique',
  DashboardFilter.none: 'Sans moteur',
  DashboardFilter.unverified: 'RTP non vérifié',
  DashboardFilter.hypotheses: 'Hypothèses',
  DashboardFilter.issues: 'Erreurs / avertissements',
};

class AdminCasinoDashboardScreen extends StatefulWidget {
  const AdminCasinoDashboardScreen({super.key});

  @override
  State<AdminCasinoDashboardScreen> createState() => _AdminCasinoDashboardScreenState();
}

class _AdminCasinoDashboardScreenState extends State<AdminCasinoDashboardScreen> {
  late final _bookmakers = casinoRepository.bookmakers();
  late final _saved = casinoData.allSettings();
  DashboardFilter _filter = DashboardFilter.all;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      appBar: AppBar(
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
        title: Text('Tableau de bord Casino', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
      ),
      body: StreamBuilder<List<CasinoBookmaker>>(
        stream: _bookmakers,
        builder: (context, bSnap) => StreamBuilder<Map<String, Map<String, dynamic>>>(
          stream: _saved,
          builder: (context, sSnap) {
            if (bSnap.hasError || sSnap.hasError) {
              return Center(child: Text('Lecture impossible : ${bSnap.error ?? sSnap.error}'));
            }
            if (!bSnap.hasData || !sSnap.hasData) return const Center(child: CircularProgressIndicator());
            final all = buildDashboard(bSnap.data!, sSnap.data!);
            final shown = all.where((e) => matchesFilter(e, _filter, _query)).toList();
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _Summary(all),
                    const SizedBox(height: 12),
                    TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'Rechercher un jeu, un bookmaker, un éditeur',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in DashboardFilter.values)
                          ChoiceChip(
                            label: Text(_filterLabels[f]!),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('${shown.length} jeu(x) affiché(s)', style: const TextStyle(color: AppColors.textGrey)),
                    const SizedBox(height: 6),
                    for (final e in shown) DashboardTile(entry: e),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final List<DashboardEntry> all;

  const _Summary(this.all);

  @override
  Widget build(BuildContext context) {
    final withEngine = all.where((e) => e.settings.engine != CasinoEngine.none).length;
    final publisherRtp = all.where((e) => e.sheet.rtpVerified).length;
    final adminRtp = all.where((e) => e.settings.rtpOrigin == RtpOrigin.admin).length;
    final ready = all.where((e) => e.settings.rulesReady).length;
    final sims = all.fold<int>(0, (a, e) => a + e.settings.labSimulations);
    Widget tile(String v, String l) => Container(
          width: 150,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
              Text(l, style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
            ],
          ),
        );
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        tile('${all.length}', 'jeux'),
        tile('$withEngine', 'avec un moteur'),
        tile('$ready', 'règles complètes'),
        tile('$publisherRtp', 'RTP éditeur vérifié'),
        tile('$adminRtp', 'RTP relevé par l\'admin'),
        tile(_compact(sims), 'parties simulées'),
        tile('v$casinoEngineVersion', 'algorithmes'),
      ],
    );
  }
}

String _compact(int n) => n >= 1000000
    ? '${num2(n / 1e6, digits: 1)} M'
    : (n >= 1000 ? '${num2(n / 1e3, digits: 0)} k' : '$n');

class DashboardTile extends StatelessWidget {
  final DashboardEntry entry;

  const DashboardTile({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final e = entry, s = e.settings;
    final rel = reliabilityStyle(reliabilityOf(e.sheet, s).level);
    final rtpText = s.engine == CasinoEngine.none ? '—' : pct(s.rtp, digits: 2);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => AdminCasinoDataScreen(bookmaker: e.bookmaker, game: e.game)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${e.game.name} • ${e.bookmaker.name}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  Text(rel.label, style: TextStyle(color: rel.color, fontWeight: FontWeight.w700, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _chip(engineLabel(s.engine, s.oddsKind)),
                  _chip('RTP $rtpText', warn: s.rtpOrigin == RtpOrigin.assumption && s.engine != CasinoEngine.none),
                  if (s.engine != CasinoEngine.none) _chip('Maison ${pct(1 - s.rtp)}'),
                  _chip(e.configState, warn: e.configState != 'Configuré'),
                  if (s.engine != CasinoEngine.none) _chip('Formules testées (v$casinoEngineVersion)'),
                  if (s.engine != CasinoEngine.none) _chip('RTP : ${s.rtpStatus.label}', warn: !s.rtpStatus.confirmed),
                  if (s.engine != CasinoEngine.none && !e.configState.startsWith('Règles'))
                    _chip('Règles : ${s.rulesStatus.label}', warn: !s.rulesStatus.confirmed),
                  () {
                    final issues = e.issues;
                    final errors = issues.where((i) => i.level == IssueLevel.error).length;
                    final warnings = issues.where((i) => i.level == IssueLevel.warning).length;
                    return _chip(
                      errors > 0
                          ? '$errors erreur(s)'
                          : (warnings > 0 ? '$warnings avertissement(s)' : 'Validation OK'),
                      warn: errors + warnings > 0,
                    );
                  }(),
                  if (s.labRuns > 0)
                    _chip('${_compact(s.labSimulations)} simulées • ${s.lastLabMs ?? '—'} ms'),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Éditeur : ${e.sheet.publisher ?? 'non vérifié'} • RTP : ${rtpOriginLabel(s.rtpOrigin)}',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12),
              ),
              if (e.sheet.unverified.isNotEmpty)
                Text(
                  'Non vérifié : ${e.sheet.unverified.join(', ')}',
                  style: const TextStyle(color: Color(0xFFE8590C), fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String t, {bool warn = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: warn ? const Color(0x1AE8590C) : const Color(0xFFF3F0FF),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(t, style: TextStyle(fontSize: 12, color: warn ? const Color(0xFFE8590C) : AppColors.textDark)),
      );
}
