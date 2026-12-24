import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/community_repository.dart';
import '../theme/app_theme.dart';

/// Admin : idées des abonnés et preuves d'inscription avec le code N23.
///
/// Pour valider une preuve, retrouvez l'ID joueur dans votre espace affilié
/// du bookmaker (liste des joueurs inscrits avec votre code), puis appuyez
/// sur « Valider ». La récompense elle-même se donne hors de l'application.
class AdminCommunityScreen extends StatefulWidget {
  const AdminCommunityScreen({super.key});

  @override
  State<AdminCommunityScreen> createState() => _AdminCommunityScreenState();
}

class _AdminCommunityScreenState extends State<AdminCommunityScreen> {
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    // Filleuls VIP payants : les mois offerts dus sont créés à l'ouverture.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _checkPaidRewards(quiet: true),
    );
  }

  Future<void> _checkPaidRewards({bool quiet = false}) async {
    if (_checking) return;
    setState(() => _checking = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await communityRepository.updatePaidRewards();
      if (created > 0 || !quiet) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              created > 0
                  ? '$created mois VIP offert${created > 1 ? 's' : ''} à des parrains ($rewardEvery filleuls payants).'
                  : 'Récompenses des filleuls payants : tout est à jour.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text('Échec : $e')));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.screenBackground,
        appBar: AppBar(
          title: Text(
            'Idées et preuves N23',
            style: AppTextStyles.leagueName.copyWith(fontSize: 17),
          ),
          backgroundColor: AppColors.screenBackground,
          elevation: 0,
          actions: [
            IconButton(
              tooltip: 'Vérifier les mois offerts (filleuls payants)',
              onPressed: _checking ? null : () => _checkPaidRewards(),
              icon: _checking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.card_giftcard_rounded),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Preuves code N23'),
              Tab(text: 'Idées'),
            ],
          ),
        ),
        body: const TabBarView(children: [_ProofsTab(), _IdeasTab()]),
      ),
    );
  }
}

String _date(DateTime? d) {
  if (d == null) return '—';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

class _ProofsTab extends StatelessWidget {
  const _ProofsTab();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PromoProof>>(
      stream: communityRepository.allProofs(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Erreur de chargement : ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return const Center(
            child: Text('Aucune preuve envoyée pour le moment.'),
          );
        }
        final pending = list
            .where((p) => p.status == ProofStatus.pending)
            .toList();
        final done = list
            .where((p) => p.status != ProofStatus.pending)
            .toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'À vérifier (${pending.length})',
              style: AppTextStyles.leagueName.copyWith(fontSize: 15),
            ),
            const SizedBox(height: 8),
            for (final p in pending) _ProofCard(proof: p),
            if (done.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Traitées (${done.length})',
                style: AppTextStyles.leagueName.copyWith(fontSize: 15),
              ),
              const SizedBox(height: 8),
              for (final p in done) _ProofCard(proof: p),
            ],
          ],
        );
      },
    );
  }
}

class _ProofCard extends StatelessWidget {
  final PromoProof proof;

  const _ProofCard({required this.proof});

  Future<void> _decide(BuildContext context, ProofStatus status) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          status == ProofStatus.approved
              ? 'Valider la preuve'
              : 'Refuser la preuve',
        ),
        content: TextField(
          controller: note,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: status == ProofStatus.approved
                ? 'Message à l\'abonné (ex. récompense envoyée)'
                : 'Raison du refus (ex. ID introuvable)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await communityRepository.setProofStatus(
        proof.id,
        status,
        adminNote: note.text,
      );
      if (status == ProofStatus.approved && proof.referredByCode.isNotEmpty) {
        final created = await communityRepository.updateReferralRewards(
          proof.referredByCode,
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              created > 0
                  ? 'Validée. Le parrain ${proof.referredByCode} a atteint $rewardEvery filleuls : '
                        '1 mois VIP offert.'
                  : 'Validée. Filleul compté pour le parrain ${proof.referredByCode}.',
            ),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Échec : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = switch (proof.status) {
      ProofStatus.pending => const Color(0xFFFF8A00),
      ProofStatus.approved => AppColors.success,
      ProofStatus.rejected => AppColors.fail,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    proof.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                Text(
                  proof.status.label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    '${proof.bookmaker} • ID ${proof.accountId}',
                  ),
                ),
                IconButton(
                  tooltip: 'Copier l\'ID',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: proof.accountId));
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('ID copié')));
                  },
                ),
              ],
            ),
            Text(
              proof.referredByCode.isEmpty
                  ? 'Sans parrain'
                  : 'Parrain : ${proof.referredByCode}',
              style: const TextStyle(color: AppColors.textGrey),
            ),
            if (proof.contact.isNotEmpty)
              SelectableText('Contact : ${proof.contact}'),
            if (proof.note.isNotEmpty) Text('Message : ${proof.note}'),
            if (proof.adminNote.isNotEmpty)
              Text('Réponse N23 : ${proof.adminNote}'),
            Text(
              'Envoyée le ${_date(proof.createdAt)}',
              style: const TextStyle(color: AppColors.textGrey),
            ),
            if (proof.status == ProofStatus.pending) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _decide(context, ProofStatus.rejected),
                      child: const Text('Refuser'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _decide(context, ProofStatus.approved),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Valider'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IdeasTab extends StatelessWidget {
  const _IdeasTab();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Idea>>(
      stream: communityRepository.allIdeas(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Erreur de chargement : ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return const Center(child: Text('Aucune idée pour le moment.'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final i in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              i.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Text(
                            _date(i.createdAt),
                            style: const TextStyle(
                              color: AppColors.textGrey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        i.text,
                        style: const TextStyle(height: 1.4),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () =>
                              communityRepository.markIdeaRead(i.id, !i.read),
                          icon: Icon(
                            i.read
                                ? Icons.mark_email_read_outlined
                                : Icons.mark_email_unread_outlined,
                          ),
                          label: Text(i.read ? 'Lue' : 'Marquer comme lue'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
