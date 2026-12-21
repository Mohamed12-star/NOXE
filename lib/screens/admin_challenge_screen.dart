import 'package:flutter/material.dart';

import '../models/challenge_model.dart';
import '../services/challenge_repository.dart';
import 'admin_coupons_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';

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
          ChallengeDayModel(
            dayNumber: i + 1,
            odds: _num(_dayOdds[i].text),
            status: _dayStatus[i],
          ),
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
                  icon: Icon(backIconFor(context), size: 18),
                  color: AppColors.textDark,
                ),
                Expanded(
                  child: Text('DÉFI MONTANT',
                      textAlign: TextAlign.center, style: AppTextStyles.screenTitle),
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
            _field(_stake, 'Mise minimale (FCFA)'),
            const SizedBox(height: 10),
            _field(_odds, 'Cote du jour (ex : 1.9)', decimal: true),
            const SizedBox(height: 10),
            _field(_goal, 'Objectif final (FCFA)'),
            const SizedBox(height: 10),
            TextField(
              controller: _duration,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(_syncDays),
              decoration: const InputDecoration(
                  labelText: 'Durée (jours, max 31)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 18),
            Text('Résultats par jour',
                style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 8),
            for (var i = 0; i < _dayOdds.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(width: 62, child: Text('Jour ${i + 1}')),
                    Expanded(
                      child: TextField(
                        controller: _dayOdds[i],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'Cote', isDense: true, border: OutlineInputBorder()),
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
                      tooltip: 'Coupons du jour ${i + 1}',
                      icon: const Icon(Icons.sports_soccer_rounded),
                      onPressed: () => Navigator.of(context).push(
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
                child: Text(_feedback!,
                    style: TextStyle(color: _error ? AppColors.fail : AppColors.success)),
              ),
          ],
        ),
      ),
    );
  }
}
