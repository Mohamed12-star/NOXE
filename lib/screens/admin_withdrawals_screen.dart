import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/affiliate_service.dart';
import '../theme/app_theme.dart';

/// Admin : demandes de retrait des parrains.
///
/// - « Envoyer via SasPay » : le serveur envoie l'argent automatiquement.
/// - « Marquer payé » : vous avez payé vous-même (depuis SasPay ou votre
///   téléphone). Utile si SasPay refuse l'envoi automatique.
/// - « Refuser » : l'argent revient dans le solde du parrain.
class AdminWithdrawalsScreen extends StatelessWidget {
  const AdminWithdrawalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.screenBackground,
        appBar: AppBar(
          title: Text('Retraits des parrains', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
          backgroundColor: AppColors.screenBackground,
          elevation: 0,
          bottom: const TabBar(
            tabs: [
              Tab(text: 'À traiter'),
              Tab(text: 'Terminés'),
            ],
          ),
        ),
        body: StreamBuilder<List<Withdrawal>>(
          stream: affiliateService.allWithdrawals(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Erreur de chargement : ${snapshot.error}'));
            }
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final all = snapshot.data!;
            final open = all.where((w) => w.status == 'pending' || w.status == 'processing').toList();
            final done = all.where((w) => w.status != 'pending' && w.status != 'processing').toList();
            return TabBarView(
              children: [
                _List(items: open, empty: 'Aucune demande en attente.'),
                _List(items: done, empty: 'Aucun retrait terminé.'),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  final List<Withdrawal> items;
  final String empty;

  const _List({required this.items, required this.empty});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Text(empty, style: const TextStyle(color: AppColors.textGrey)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) => _WithdrawalCard(w: items[i]),
    );
  }
}

class _WithdrawalCard extends StatefulWidget {
  final Withdrawal w;

  const _WithdrawalCard({required this.w});

  @override
  State<_WithdrawalCard> createState() => _WithdrawalCardState();
}

class _WithdrawalCardState extends State<_WithdrawalCard> {
  bool _busy = false;

  Future<void> _run(String action, {String note = ''}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final status = await affiliateService.adminAction(widget.w.id, action, note);
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (status) {
            'paid' => 'Retrait payé.',
            'processing' => 'Envoi en cours chez SasPay. Touchez « Vérifier » dans un instant.',
            'rejected' => 'Retrait refusé : le parrain a été remboursé.',
            'failed' => 'Échec SasPay : le parrain a été remboursé.',
            _ => 'Statut : $status',
          }),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString()), duration: const Duration(seconds: 8)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<String?> _askNote(String title, String hint, String confirm) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(confirm)),
        ],
      ),
    );
  }

  Future<void> _approve() async {
    final w = widget.w;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Envoyer via SasPay ?'),
        content: Text('${formatFcfa(w.amount)} vers ${w.methodLabel} ${w.msisdn} (${w.fullName}).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Envoyer')),
        ],
      ),
    );
    if (ok == true) await _run('approve');
  }

  Future<void> _markPaid() async {
    final note = await _askNote('Marquer comme payé', 'Référence du paiement (facultatif)', 'Payé');
    if (note != null) await _run('mark_paid', note: note);
  }

  Future<void> _reject() async {
    final note = await _askNote('Refuser ce retrait', 'Motif (visible par le parrain)', 'Refuser');
    if (note != null) await _run('reject', note: note);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    final date = w.createdAt;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(formatFcfa(w.amount), style: AppTextStyles.screenTitle.copyWith(fontSize: 20))),
              Text(
                w.statusLabel,
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${w.fullName} • ${w.email}', style: const TextStyle(fontSize: 13)),
          Row(
            children: [
              Expanded(
                child: Text('${w.methodLabel} (${w.country}) • ${w.msisdn}', style: const TextStyle(fontSize: 13)),
              ),
              IconButton(
                tooltip: 'Copier le numéro',
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () => Clipboard.setData(ClipboardData(text: w.msisdn)),
              ),
            ],
          ),
          if (date != null)
            Text(
              'Demandé le ${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} '
              'à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(color: AppColors.textGrey, fontSize: 12),
            ),
          if ((w.lastError ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(w.lastError!, style: const TextStyle(color: AppColors.fail, fontSize: 12)),
          ],
          if ((w.adminNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Note : ${w.adminNote}', style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
          ],
          if (w.status == 'pending' || w.status == 'processing') ...[
            const SizedBox(height: 10),
            if (_busy)
              const Center(child: CircularProgressIndicator())
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (w.status == 'pending') ...[
                    ElevatedButton(onPressed: _approve, child: const Text('Envoyer via SasPay')),
                    OutlinedButton(onPressed: _markPaid, child: const Text('Marquer payé')),
                    TextButton(
                      onPressed: _reject,
                      child: const Text('Refuser', style: TextStyle(color: AppColors.fail)),
                    ),
                  ],
                  if (w.status == 'processing')
                    ElevatedButton(onPressed: () => _run('refresh'), child: const Text('Vérifier')),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
