import 'package:flutter/material.dart';

import '../models/challenge_model.dart';
import '../services/challenge_repository.dart';
import 'admin_ai_coupons_screen.dart';
import 'admin_coupons_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';
import '../widgets/push_once.dart';

/// Admin tool: publish / edit the "Défi Montant" shown to all users.
/// Two challenges: "RÉCENT" (en cours) and "HISTORIQUE" (terminé).
class AdminChallengeScreen extends StatefulWidget {
  const AdminChallengeScreen({super.key});

  @override
  State<AdminChallengeScreen> createState() => _AdminChallengeScreenState();
}

class _AdminChallengeScreenState extends State<AdminChallengeScreen> {
  String _id = 'recent';
  final _stake = TextEditingController();
  final _odds = TextEditingController();
  final _goal = TextEditingController();
  final _duration = TextEditingController(text: '7');
  List<TextEditingController> _dayOdds = [];
  List<ChallengeDayStatus> _dayStatus = [];
  String? _feedback;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final c = challengeRepository.challengeFor(_id);
    _stake.text = c == null ? '' : '${c.minStakeFcfa}';
    _odds.text = c == null ? '' : '${c.dailyOdds}';
    _goal.text = c == null ? '' : '${c.finalGoalFcfa}';
    _duration.text = c == null ? '7' : '${c.durationDays}';
    _dayOdds = [
      for (final d in c?.days ?? const <ChallengeDayModel>[])
        TextEditingController(text: d.odds == null ? '' : '${d.odds}'),
    ];
    _dayStatus = [for (final d in c?.days ?? const <ChallengeDayModel>[]) d.status];
    _syncDays();
    _feedback = null;
  }

  int get _n => (int.tryParse(_duration.text) ?? 0).clamp(0, 31);

  /// Keeps the per-day rows in line with the chosen duration.
  void _syncDays() {
    while (_dayOdds.length < _n) {
      _dayOdds.add(TextEditingController());
      _dayStatus.add(ChallengeDayStatus.pending);
    }
    while (_dayOdds.length > _n) {
      _dayOdds.removeLast().dispose();
      _dayStatus.removeLast();
    }
  }

  double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  Future<void> _save() async {
    final stake = int.tryParse(_stake.text.trim());
    final odds = _num(_odds.text);
    final goal = int.tryParse(_goal.text.trim());
    if (stake == null || odds == null || goal == null || _n == 0) {
      setState(() {
        _error = true;
        _feedback = "Remplissez la mise, la cote, l'objectif et la durée.";
      });
      return;
    }
    final model = ChallengeModel(
      minStakeFcfa: stake,
      dailyOdds: odds,
      finalGoalFcfa: goal,
      durationDays: _n,
      days: [
        for (var i = 0; i < _n; i++)
          ChallengeDayModel(dayNumber: i + 1, odds: _num(_dayOdds[i].text), status: _dayStatus[i]),
      ],
    );
    try {
      await challengeRepository.save(_id, model);
      if (!mounted) return;
      setState(() {
        _error = false;
        _feedback = 'Enregistré : visible par tous les utilisateurs.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _feedback = 'Action refusée (règles Firestore non publiées ?).';
      });
    }
  }

  Future<void> _remove() async {
    try {
      await challengeRepository.remove(_id);
      if (!mounted) return;
      setState(() {
        _load();
        _error = false;
        _feedback = "Défi retiré : plus rien n'est affiché aux utilisateurs.";
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _feedback = 'Action refusée.';
      });
    }
  }

  /// Premier jour pas encore validé (celui à préparer).
  int get _nextDay {
    for (var i = 0; i < _dayStatus.length; i++) {
      if (_dayStatus[i] != ChallengeDayStatus.validated) return i + 1;
    }
    return _dayStatus.isEmpty ? 1 : _dayStatus.length;
  }

  /// L'IA prépare le coupon d'un jour à la cote du jour ; la cote obtenue
  /// est reportée sur ce jour, qui passe « En cours ».
  Future<void> _generateDay(int day) async {
    final target = _num(_odds.text) ?? 1.5;
    if (target < 1.2 || target > 5) {
      setState(() {
        _error = true;
        _feedback = 'Cote du jour entre 1,20 et 5 pour la montante.';
      });
      return;
    }
    final total = await pushOnce<double>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminAiCouponsScreen(
          montante: MontanteRequest(day: day, target: target, challenge: _id),
        ),
      ),
    );
    if (total == null || !mounted || day > _dayOdds.length) return;
    setState(() {
      _dayOdds[day - 1].text = '$total';
      _dayStatus[day - 1] = ChallengeDayStatus.inProgress;
      _error = false;
      _feedback = 'Jour $day publié (cote $total). Touchez « Enregistrer le défi » pour l\'afficher.';
    });
  }

  Widget _montanteCard() {
    final target = _num(_odds.text);
    Widget chip(double v) => ChoiceChip(
      label: Text(v.toStringAsFixed(2).replaceAll('.', ',')),
      selected: target == v,
      onSelected: (_) => setState(() => _odds.text = '$v'),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF241433), Color(0xFF1A1A2E)]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFB066)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MONTANTE AVEC L\'IA',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Cote visée par jour (elle remplit « Cote du jour ») :',
            style: TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [chip(1.5), chip(1.8), chip(2.0)]),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _n == 0 ? null : () => _generateDay(_nextDay),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text('Générer le jour $_nextDay avec l\'IA'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Ou touchez ✨ sur la ligne d\'un jour. Vous relisez le coupon avant de le publier.',
            style: TextStyle(color: Colors.white60, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {bool decimal = false}) {
    return TextField(
      controller: c,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    );
  }

  static const _statusLabels = {
    ChallengeDayStatus.pending: 'En attente',
    ChallengeDayStatus.inProgress: 'En cours',
    ChallengeDayStatus.validated: 'Validé',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(backIconFor(context), size: 24),
                  color: AppColors.textDark,
                ),
                Expanded(
                  child: Text('DÉFI MONTANT', textAlign: TextAlign.center, style: AppTextStyles.screenTitle),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'recent', label: Text('RÉCENT (en cours)')),
                ButtonSegment(value: 'history', label: Text('HISTORIQUE')),
              ],
              selected: {_id},
              onSelectionChanged: (s) => setState(() {
                _id = s.first;
                _load();
              }),
            ),
            const SizedBox(height: 16),
            _montanteCard(),
            const SizedBox(height: 16),
            _field(_stake, 'Mise minimale (FCFA)'),
            const SizedBox(height: 10),
            TextField(
              controller: _odds,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Cote du jour (ex : 1.5)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            _field(_goal, 'Objectif final (FCFA)'),
            const SizedBox(height: 10),
            TextField(
              controller: _duration,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(_syncDays),
              decoration: const InputDecoration(labelText: 'Durée (jours, max 31)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 18),
            Text('Résultats par jour', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 8),
            for (var i = 0; i < _dayOdds.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(width: 52, child: Text('Jour ${i + 1}')),
                    Expanded(
                      child: TextField(
                        controller: _dayOdds[i],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Cote',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<ChallengeDayStatus>(
                        initialValue: _dayStatus[i],
                        isDense: true,
                        decoration: const InputDecoration(border: OutlineInputBorder()),
                        items: [
                          for (final s in ChallengeDayStatus.values)
                            DropdownMenuItem(value: s, child: Text(_statusLabels[s]!)),
                        ],
                        onChanged: (v) => setState(() => _dayStatus[i] = v!),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Générer le jour ${i + 1} avec l\'IA',
                      icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.primaryDark),
                      onPressed: () => _generateDay(i + 1),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Coupons du jour ${i + 1}',
                      icon: const Icon(Icons.sports_soccer_rounded),
                      onPressed: () => pushOnce(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminCouponsScreen(
                            fixedCategory: ChallengeRepository.dayCategory(_id, i + 1),
                            title: 'Défi Montant — Jour ${i + 1}',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: _save, child: const Text('Enregistrer le défi')),
            TextButton(
              onPressed: _remove,
              child: const Text('Retirer ce défi', style: TextStyle(color: AppColors.fail)),
            ),
            if (_feedback != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_feedback!, style: TextStyle(color: _error ? AppColors.fail : AppColors.success)),
              ),
          ],
        ),
      ),
    );
  }
}
