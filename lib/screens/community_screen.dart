import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/affiliate_service.dart';
import '../services/casino_repository.dart';
import '../services/community_repository.dart';
import '../services/vip_controller.dart';
import '../theme/app_theme.dart';

/// Espace abonné : proposer une idée, ou prouver son inscription chez un
/// bookmaker avec le code promo N23 pour recevoir une récompense.
class CommunityScreen extends StatelessWidget {
  /// Onglet ouvert au départ : 0 = idées, 1 = récompenses.
  final int initialTab;

  const CommunityScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    final signedIn = FirebaseAuth.instance.currentUser != null;
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        backgroundColor: AppColors.screenBackground,
        appBar: AppBar(
          title: Text(
            'Idées et récompenses',
            style: AppTextStyles.leagueName.copyWith(fontSize: 17),
          ),
          backgroundColor: AppColors.screenBackground,
          elevation: 0,
          bottom: const TabBar(
            tabs: [
              Tab(
                icon: Icon(Icons.lightbulb_outline_rounded),
                text: 'Mes idées',
              ),
              Tab(
                icon: Icon(Icons.workspace_premium_rounded),
                text: 'Code N23',
              ),
            ],
          ),
        ),
        body: signedIn
            ? const TabBarView(children: [IdeasTab(), ProofTab()])
            : const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Connectez-vous pour envoyer une idée ou une preuve d\'inscription.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
      ),
    );
  }
}

String _date(DateTime? d) {
  if (d == null) return 'à l\'instant';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String _defaultName() => FirebaseAuth.instance.currentUser?.displayName ?? '';

// ------------------------------------------------------------ idées

class IdeasTab extends StatefulWidget {
  const IdeasTab({super.key});

  @override
  State<IdeasTab> createState() => _IdeasTabState();
}

class _IdeasTabState extends State<IdeasTab> {
  final _name = TextEditingController(text: _defaultName());
  final _text = TextEditingController();
  bool _sending = false;
  String? _error;
  late final Stream<List<Idea>> _mine = communityRepository.myIdeas();

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final err = checkIdea(_name.text, _text.text);
    setState(() => _error = err);
    if (err != null || _sending) return;
    setState(() => _sending = true);
    try {
      await communityRepository.submitIdea(name: _name.text, text: _text.text);
      _text.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Merci ! Votre idée est envoyée.')),
        );
      }
    } catch (e) {
      setState(
        () =>
            _error = 'Envoi impossible. Vérifiez votre connexion et réessayez.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Card(
          children: [
            const Text(
              'Une idée pour améliorer N23 ? Écrivez-la : l\'équipe lit toutes les propositions.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: nameMaxLength,
              decoration: const InputDecoration(
                labelText: 'Votre nom',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _text,
              maxLength: ideaMaxLength,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Votre idée',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.fail)),
            const SizedBox(height: 8),
            _SendButton(
              sending: _sending,
              label: 'Envoyer mon idée',
              onPressed: _send,
            ),
          ],
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<Idea>>(
          stream: _mine,
          builder: (context, snap) {
            final list = snap.data ?? const [];
            if (list.isEmpty) return const SizedBox.shrink();
            return _Card(
              children: [
                const Text(
                  'Mes idées envoyées',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final i in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      i.read
                          ? Icons.mark_email_read_outlined
                          : Icons.schedule_send_outlined,
                      color: i.read ? AppColors.success : AppColors.textGrey,
                    ),
                    title: Text(
                      i.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${_date(i.createdAt)} • ${i.read ? 'Lue par l\'équipe' : 'Envoyée'}',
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

// ------------------------------------------------------------ preuve code N23

class ProofTab extends StatefulWidget {
  const ProofTab({super.key});

  @override
  State<ProofTab> createState() => _ProofTabState();
}

class _ProofTabState extends State<ProofTab> {
  static const _fallbackBookmakers = [
    '1xBet',
    '1win',
    '888Starz',
    'Melbet',
    'Betclic',
    'Megapari',
  ];

  final _name = TextEditingController(text: _defaultName());
  final _accountId = TextEditingController();
  final _contact = TextEditingController();
  final _note = TextEditingController();
  String? _bookmaker;
  bool _sending = false;
  String? _error;
  late final Stream<List<CasinoBookmaker>> _bookmakers = casinoRepository
      .bookmakers();
  late final Stream<List<PromoProof>> _mine = communityRepository.myProofs();

  @override
  void dispose() {
    _name.dispose();
    _accountId.dispose();
    _contact.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final err = checkProof(_name.text, _bookmaker ?? '', _accountId.text);
    setState(() => _error = err);
    if (err != null || _sending) return;
    setState(() => _sending = true);
    try {
      await communityRepository.submitProof(
        name: _name.text,
        bookmaker: _bookmaker!,
        accountId: _accountId.text,
        contact: _contact.text,
        note: _note.text,
      );
      _accountId.clear();
      _note.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Preuve envoyée. L\'équipe N23 la vérifie.'),
          ),
        );
      }
    } catch (e) {
      setState(
        () =>
            _error = 'Envoi impossible. Vérifiez votre connexion et réessayez.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ReferralRewardCard(),
        _Card(
          children: [
            const Row(
              children: [
                Icon(Icons.workspace_premium_rounded, color: Color(0xFFFF8A00)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Inscrit avec le code N23 ? Recevez une récompense',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Donnez l\'identifiant (ID joueur) de votre compte chez le bookmaker. Vous le trouvez dans votre '
              'profil sur le site ou l\'application du bookmaker. L\'équipe N23 vérifie qu\'il a bien été créé '
              'avec le code N23, puis vous contacte pour la récompense.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: nameMaxLength,
              decoration: const InputDecoration(
                labelText: 'Votre nom',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<CasinoBookmaker>>(
              stream: _bookmakers,
              builder: (context, snap) {
                final names = (snap.data ?? const <CasinoBookmaker>[])
                    .map((b) => b.name)
                    .toList();
                final options = names.isEmpty ? _fallbackBookmakers : names;
                return DropdownButtonFormField<String>(
                  initialValue: options.contains(_bookmaker)
                      ? _bookmaker
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Bookmaker',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final n in options)
                      DropdownMenuItem(value: n, child: Text(n)),
                  ],
                  onChanged: (v) => setState(() => _bookmaker = v),
                );
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _accountId,
              maxLength: accountIdMaxLength,
              decoration: const InputDecoration(
                labelText: 'ID de votre compte bookmaker',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _contact,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Téléphone ou WhatsApp (facultatif)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLength: 300,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Message (facultatif)',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.fail)),
            const SizedBox(height: 8),
            _SendButton(
              sending: _sending,
              label: 'Envoyer ma preuve',
              onPressed: _send,
            ),
          ],
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<PromoProof>>(
          stream: _mine,
          builder: (context, snap) {
            final list = snap.data ?? const [];
            if (list.isEmpty) return const SizedBox.shrink();
            return _Card(
              children: [
                const Text(
                  'Mes demandes',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final p in list) _ProofTile(proof: p),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ProofTile extends StatelessWidget {
  final PromoProof proof;

  const _ProofTile({required this.proof});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (proof.status) {
      ProofStatus.pending => (
        Icons.hourglass_top_rounded,
        const Color(0xFFFF8A00),
      ),
      ProofStatus.approved => (Icons.check_circle_rounded, AppColors.success),
      ProofStatus.rejected => (Icons.cancel_rounded, AppColors.fail),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text('${proof.bookmaker} • ID ${proof.accountId}'),
      subtitle: Text(
        [
          '${proof.status.label} • ${_date(proof.createdAt)}',
          if (proof.status == ProofStatus.approved && proof.adminNote.isEmpty)
            'L\'équipe N23 vous contacte pour votre récompense.',
          if (proof.adminNote.isNotEmpty) 'Équipe N23 : ${proof.adminNote}',
        ].join('\n'),
      ),
    );
  }
}

// ------------------------------------------------------------ récompense parrain

/// Progression du parrain vers son mois VIP offert, et ses récompenses à activer.
class ReferralRewardCard extends StatefulWidget {
  const ReferralRewardCard({super.key});

  @override
  State<ReferralRewardCard> createState() => _ReferralRewardCardState();
}

class _ReferralRewardCardState extends State<ReferralRewardCard> {
  late final Stream<AffiliateWallet?> _wallet = affiliateService.wallet();
  late final Stream<ReferralProgress> _progress = communityRepository
      .myProgress();
  late final Stream<List<Reward>> _rewards = communityRepository.myRewards();
  String? _busy;

  Future<void> _claim(Reward r) async {
    setState(() => _busy = r.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await vipController.redeem(r.keyId);
      final ok =
          res.status == RedeemStatus.success ||
          res.status == RedeemStatus.restored;
      if (ok || res.status == RedeemStatus.alreadyUsed) {
        await communityRepository.markRewardClaimed(r.id);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Votre mois VIP est activé !'
                : 'Activation impossible, réessayez plus tard.',
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Activation impossible, réessayez plus tard.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AffiliateWallet?>(
      stream: _wallet,
      builder: (context, w) {
        final code = w.data?.code ?? '';
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95)],
              ),
            ),
            child: StreamBuilder<ReferralProgress>(
              stream: _progress,
              builder: (context, p) {
                final progress = p.data ?? const ReferralProgress();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '$rewardEvery filleuls = 1 mois VIP offert',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${code.isEmpty ? 'Partagez votre code de parrainage (menu « Parrainage & gains »).' : 'Votre code de parrainage : $code.'} '
                      'Deux compteurs séparés, quelle que soit votre formule VIP : chaque tranche de $rewardEvery '
                      'filleuls dans l\'un ou l\'autre vous offre un mois.',
                      style: const TextStyle(
                        color: Colors.white70,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ProgressLine(
                      label: 'Filleuls VIP payants',
                      hint: 'abonnement payé dans l\'application',
                      count: w.data?.paidReferrals ?? 0,
                    ),
                    const SizedBox(height: 12),
                    _ProgressLine(
                      label: 'Filleuls bookmaker N23',
                      hint: 'compte créé avec le code N23, preuve validée',
                      count: progress.validated,
                    ),
                    StreamBuilder<List<Reward>>(
                      stream: _rewards,
                      builder: (context, r) {
                        final list = r.data ?? const [];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final reward in list)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: reward.claimed
                                    ? Text(
                                        '✓ Mois VIP (${reward.milestone} ${reward.track.label}) : activé',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                        ),
                                      )
                                    : ElevatedButton.icon(
                                        onPressed: _busy == null
                                            ? () => _claim(reward)
                                            : null,
                                        icon: const Icon(
                                          Icons.card_giftcard_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          'Activer mon mois VIP (${reward.milestone} ${reward.track.label})',
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFFFFB066,
                                          ),
                                          foregroundColor: const Color(
                                            0xFF1E1B4B,
                                          ),
                                        ),
                                      ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ProgressLine extends StatelessWidget {
  final String label, hint;
  final int count;

  const _ProgressLine({
    required this.label,
    required this.hint,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    final toward = count % rewardEvery;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '$toward / $rewardEvery',
              style: const TextStyle(
                color: Color(0xFFFFB066),
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: toward / rewardEvery,
            minHeight: 8,
            backgroundColor: Colors.white24,
            valueColor: const AlwaysStoppedAnimation(Color(0xFFFFB066)),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          count >= rewardEvery ? '$hint • $count au total' : hint,
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ éléments

class _Card extends StatelessWidget {
  final List<Widget> children;

  const _Card({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _SendButton extends StatelessWidget {
  final bool sending;
  final String label;
  final VoidCallback onPressed;

  const _SendButton({
    required this.sending,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
    onPressed: sending ? null : onPressed,
    icon: sending
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.send_rounded, size: 18),
    label: Text(label),
    style: ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFFE8590C),
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
