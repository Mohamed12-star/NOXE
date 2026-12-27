import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/vip_plans.dart';
import '../services/affiliate_service.dart';
import '../services/referral_link.dart';
import '../theme/app_theme.dart';

/// Parrainage : code à partager, filleuls, portefeuille et retraits.
class AffiliateScreen extends StatefulWidget {
  const AffiliateScreen({super.key});

  @override
  State<AffiliateScreen> createState() => _AffiliateScreenState();
}

class _AffiliateScreenState extends State<AffiliateScreen> {
  String? _setupError;
  String _downloadUrl = 'https://t.me/n23pronos';

  @override
  void initState() {
    super.initState();
    _setup();
  }

  Future<void> _setup() async {
    setState(() => _setupError = null);
    try {
      await affiliateService.ensureCode();
    } catch (e) {
      if (mounted) setState(() => _setupError = e.toString());
    }
    try {
      final config = await FirebaseFirestore.instance.collection('config').doc('app').get();
      final url = config.data()?['updateUrl'] as String?;
      if (url != null && url.isNotEmpty && mounted) setState(() => _downloadUrl = url);
    } catch (_) {}
  }

  /// Message partagé : le lien applique le code tout seul ; le code et le
  /// lien de l'app Android restent indiqués pour ceux qui l'installent.
  String _shareText(String code) =>
      "Je te conseille N23 Pronos pour les pronostics foot ⚽🔥\n"
      "Inscris-toi avec mon lien : ${referralLinkFor(code)}\n"
      "Tu as déjà l'app Android ($_downloadUrl) ? Entre mon code $code dans Menu > Parrainage & gains.";

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what copié !')));
  }

  /// Partage par le menu du téléphone (WhatsApp, Telegram, SMS…) ; à défaut,
  /// WhatsApp ; à défaut, le message est copié.
  Future<void> _share(String code) async {
    final text = _shareText(code);
    try {
      final result = await SharePlus.instance.share(ShareParams(text: text, subject: 'N23 Pronos'));
      if (result.status != ShareResultStatus.unavailable) return;
    } catch (_) {}
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _copy(text, 'Message');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      appBar: AppBar(
        title: Text('Parrainage & gains', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
      ),
      body: StreamBuilder<AffiliateWallet?>(
        stream: affiliateService.wallet(),
        builder: (context, snapshot) {
          final wallet = snapshot.data;
          if (wallet == null) {
            return Center(
              child: _setupError != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_setupError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          ElevatedButton(onPressed: _setup, child: const Text('Réessayer')),
                        ],
                      ),
                    )
                  : const CircularProgressIndicator(),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _CodeCard(
                code: wallet.code,
                onCopyCode: () => _copy(wallet.code, 'Code'),
                onCopyLink: () => _copy(referralLinkFor(wallet.code), 'Lien'),
                onShare: () => _share(wallet.code),
              ),
              const SizedBox(height: 14),
              _WalletCard(wallet: wallet),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Stat(label: 'Filleuls inscrits', value: '${wallet.referredCount}'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Stat(label: 'Filleuls VIP', value: '${wallet.paidReferrals}'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const _HowItWorks(),
              const SizedBox(height: 18),
              const _SponsorBox(),
              const SizedBox(height: 18),
              Text('Mes retraits', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
              const SizedBox(height: 8),
              const _MyWithdrawals(),
              const SizedBox(height: 18),
              Text('Historique', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
              const SizedBox(height: 8),
              const _History(),
            ],
          );
        },
      ),
    );
  }
}

BoxDecoration _card() => BoxDecoration(
  color: AppColors.cardBackground,
  borderRadius: BorderRadius.circular(18),
  boxShadow: const [BoxShadow(color: Color(0x11000000), blurRadius: 12, offset: Offset(0, 4))],
);

class _CodeCard extends StatelessWidget {
  final String code;
  final VoidCallback onCopyCode;
  final VoidCallback onCopyLink;
  final VoidCallback onShare;

  const _CodeCard({required this.code, required this.onCopyCode, required this.onCopyLink, required this.onShare});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF8A00), Color(0xFFFF3D57)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MON CODE DE PARRAINAGE',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              SelectableText(
                code,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                ),
              ),
              IconButton(
                onPressed: onCopyCode,
                tooltip: 'Copier le code',
                icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'MON LIEN DE PARRAINAGE',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              referralLinkFor(code).replaceFirst('https://', ''),
              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Gagnez ${formatFcfa(kWeeklyPlan.commission)} ou ${formatFcfa(kMonthlyPlan.commission)} '
            'pour chaque ami qui devient VIP.',
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onCopyLink,
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Copier le lien'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onShare,
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Partager'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFFFF3D57),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WalletCard extends StatefulWidget {
  final AffiliateWallet wallet;

  const _WalletCard({required this.wallet});

  @override
  State<_WalletCard> createState() => _WalletCardState();
}

class _WalletCardState extends State<_WalletCard> with SingleTickerProviderStateMixin {
  // Halo qui « respire » autour du bouton quand le retrait est disponible.
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.wallet;
    final inProgress = w.held > 0;
    final canWithdraw = !inProgress && w.balance >= kMinWithdrawal;
    final progress = (w.balance / kMinWithdrawal).clamp(0.0, 1.0);
    final missing = kMinWithdrawal - w.balance;

    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF241433), Color(0xFF1A1A2E), Color(0xFF0F0F1C)],
          ),
        ),
        child: Stack(
          children: [
            // Décor : deux halos orange en arrière-plan.
            Positioned(top: -70, right: -50, child: _blob(200, const Color(0x55FF8A00))),
            Positioned(bottom: -90, left: -60, child: _blob(220, const Color(0x33FF3D57))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFFF8A00), Color(0xFFFF3D57)]),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Mon portefeuille',
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        ),
                        child: const Text(
                          'N23 • FCFA',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text('Solde disponible', style: TextStyle(color: Colors.white60, fontSize: 12)),
                  const SizedBox(height: 4),
                  // Le solde « compte » jusqu'à sa valeur à chaque changement.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: w.balance.toDouble()),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          formatFcfa(value.round()).replaceAll(' FCFA', ''),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'FCFA',
                          style: TextStyle(color: Color(0xFFFFB066), fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _progressBar(progress, canWithdraw, inProgress, missing),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: _miniTile(Icons.hourglass_top_rounded, 'En cours', w.held)),
                      const SizedBox(width: 8),
                      Expanded(child: _miniTile(Icons.check_circle_rounded, 'Déjà retiré', w.totalWithdrawn)),
                      const SizedBox(width: 8),
                      Expanded(child: _miniTile(Icons.trending_up_rounded, 'Gains totaux', w.totalEarned)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _button(context, canWithdraw, inProgress),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );

  Widget _progressBar(double progress, bool canWithdraw, bool inProgress, int missing) {
    final String text;
    final IconData icon;
    final Color color;
    if (inProgress) {
      text = 'Votre retrait est en cours de traitement';
      icon = Icons.schedule_rounded;
      color = const Color(0xFFFFC266);
    } else if (canWithdraw) {
      text = 'Retrait disponible dès maintenant';
      icon = Icons.verified_rounded;
      color = AppColors.success;
    } else {
      text = 'Encore ${formatFcfa(missing)} pour débloquer le retrait';
      icon = Icons.lock_clock_rounded;
      color = Colors.white70;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 8,
            color: Colors.white.withValues(alpha: 0.10),
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => FractionallySizedBox(
                widthFactor: value,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: canWithdraw || inProgress
                          ? const [Color(0xFF2ECE89), Color(0xFF7CF5B8)]
                          : const [Color(0xFFFF8A00), Color(0xFFFFC266)],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _miniTile(IconData icon, String label, int amount) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: const Color(0xFFFFB066)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatFcfa(amount),
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
      ],
    ),
  );

  Widget _button(BuildContext context, bool canWithdraw, bool inProgress) {
    if (!canWithdraw) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(inProgress ? Icons.hourglass_top_rounded : Icons.lock_rounded, size: 17, color: Colors.white54),
            const SizedBox(width: 8),
            Text(
              inProgress ? 'Retrait en cours de traitement' : 'Retrait dès ${formatFcfa(kMinWithdrawal)}',
              style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }
    return AnimatedBuilder(
      animation: _glow,
      builder: (context, child) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF6A00).withValues(alpha: 0.25 + 0.35 * _glow.value),
              blurRadius: 12 + 14 * _glow.value,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: child,
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFF8A00), Color(0xFFFF3D57)]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => showWithdrawSheet(context, widget.wallet.balance),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.bolt_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    'Retirer ${formatFcfa(widget.wallet.balance)}',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;

  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: _card(),
      child: Column(
        children: [
          FittedBox(child: Text(value, style: AppTextStyles.leagueName.copyWith(fontSize: 16))),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textGrey, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: AppColors.primary,
            child: Text(
              n,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35))),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Comment ça marche ?', style: AppTextStyles.categoryTitle),
          const SizedBox(height: 10),
          step('1', 'Partagez votre lien (ou votre code) à vos amis.'),
          step(
            '2',
            'Ils s\'inscrivent avec votre lien, ou entrent votre code dans « Parrainage & gains », avant leur premier abonnement.',
          ),
          step(
            '3',
            'À leur premier abonnement VIP, vous gagnez ${formatFcfa(kWeeklyPlan.commission)} '
                '(formule semaine) ou ${formatFcfa(kMonthlyPlan.commission)} (formule mois).',
          ),
          step(
            '4',
            'Dès ${formatFcfa(kMinWithdrawal)}, retirez vos gains sur votre mobile money. '
                'Chaque retrait est vérifié puis envoyé par notre équipe.',
          ),
        ],
      ),
    );
  }
}

/// Saisie du code de son propre parrain (une seule fois, avant le 1er achat).
class _SponsorBox extends StatefulWidget {
  const _SponsorBox();

  @override
  State<_SponsorBox> createState() => _SponsorBoxState();
}

class _SponsorBoxState extends State<_SponsorBox> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await affiliateService.applyCode(_controller.text);
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: affiliateService.sponsorship(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox.shrink();
        if (info.referredByCode != null) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: _card(),
            child: Row(
              children: [
                const Icon(Icons.handshake_outlined, color: AppColors.success),
                const SizedBox(width: 10),
                Expanded(child: Text('Vous avez été parrainé avec le code ${info.referredByCode}.')),
              ],
            ),
          );
        }
        if (info.hasPaid) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: _card(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Un ami vous a invité ?', style: AppTextStyles.categoryTitle),
              const SizedBox(height: 4),
              const Text(
                'Entrez son code avant votre premier abonnement VIP.',
                style: TextStyle(color: AppColors.textGrey, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      decoration: const InputDecoration(hintText: 'CODE', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _busy ? null : _apply,
                    child: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Valider'),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.fail, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MyWithdrawals extends StatelessWidget {
  const _MyWithdrawals();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Withdrawal>>(
      stream: affiliateService.myWithdrawals(),
      builder: (context, snapshot) {
        final list = snapshot.data ?? const [];
        if (list.isEmpty) {
          return const Text('Aucun retrait pour le moment.', style: TextStyle(color: AppColors.textGrey));
        }
        return Column(
          children: [
            for (final w in list)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: _card(),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatFcfa(w.amount), style: AppTextStyles.categoryTitle),
                          Text(
                            '${w.methodLabel} • ${w.msisdn}',
                            style: const TextStyle(color: AppColors.textGrey, fontSize: 12),
                          ),
                          if (w.status == 'rejected' && (w.adminNote ?? '').isNotEmpty)
                            Text(w.adminNote!, style: const TextStyle(color: AppColors.fail, fontSize: 12)),
                        ],
                      ),
                    ),
                    _StatusChip(status: w.status, label: w.statusLabel),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  final String label;

  const _StatusChip({required this.status, required this.label});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'paid' => AppColors.success,
      'rejected' || 'failed' => AppColors.fail,
      _ => AppColors.pending,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<WalletEntry>>(
      stream: affiliateService.history(),
      builder: (context, snapshot) {
        final list = snapshot.data ?? const [];
        if (list.isEmpty) {
          return const Text(
            'Vos commissions apparaîtront ici dès que vos filleuls deviendront VIP.',
            style: TextStyle(color: AppColors.textGrey),
          );
        }
        return Container(
          decoration: _card(),
          child: Column(
            children: [
              for (final e in list)
                ListTile(
                  dense: true,
                  leading: Icon(
                    e.amount >= 0 ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: e.amount >= 0 ? AppColors.success : AppColors.textDark,
                  ),
                  title: Text(e.label, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    [if (e.fromName != null) e.fromName!, if (e.createdAt != null) _date(e.createdAt!)].join(' • '),
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Text(
                    '${e.amount >= 0 ? '+' : ''}${formatFcfa(e.amount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: e.amount >= 0 ? AppColors.success : AppColors.textDark,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

// ------------------------------------------------------------ retrait

Future<void> showWithdrawSheet(BuildContext context, int balance) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _WithdrawSheet(balance: balance),
  );
}

class _WithdrawSheet extends StatefulWidget {
  final int balance;

  const _WithdrawSheet({required this.balance});

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

/// Couleur de marque de chaque opérateur (pastille du choix).
Color _operatorColor(String label) {
  final l = label.toLowerCase();
  if (l.contains('orange')) return const Color(0xFFFF7900);
  if (l.contains('moov')) return const Color(0xFF0066B3);
  if (l.contains('mtn')) return const Color(0xFFFFCC00);
  if (l.contains('wave')) return const Color(0xFF1DC8F2);
  if (l.contains('free')) return const Color(0xFFCD0000);
  return const Color(0xFF8E24AA);
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  PayoutCountry _country = kPayoutCountries.first;
  late String _method = _country.methods.keys.first;
  late int _amount = widget.balance;
  final _phone = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  bool _remembered = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prefillFromLastWithdrawal();
  }

  /// Reprend automatiquement le dernier compte mobile money utilisé.
  Future<void> _prefillFromLastWithdrawal() async {
    try {
      final list = await affiliateService.myWithdrawals().first;
      if (!mounted || list.isEmpty) return;
      final last = list.first;
      final country = kPayoutCountries.where((c) => c.code == last.country).firstOrNull;
      if (country == null || !country.methods.containsKey(last.method)) return;
      if (_phone.text.isNotEmpty || _name.text.isNotEmpty) return;
      var phone = last.msisdn.replaceAll(RegExp(r'\D'), '');
      if (phone.startsWith(country.dial)) phone = phone.substring(country.dial.length);
      setState(() {
        _country = country;
        _method = last.method;
        _phone.text = phone;
        _name.text = last.fullName;
        _remembered = true;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_amount < kMinWithdrawal) {
      setState(() => _error = 'Le retrait minimum est de ${formatFcfa(kMinWithdrawal)}.');
      return;
    }
    if (_amount > widget.balance) {
      setState(() => _error = 'Solde insuffisant.');
      return;
    }
    if (_phone.text.replaceAll(RegExp(r'\D'), '').length < 8) {
      setState(() => _error = 'Entrez votre numéro mobile money.');
      return;
    }
    if (_name.text.trim().length < 3) {
      setState(() => _error = 'Entrez le nom du titulaire du compte.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Confirmer le retrait ?'),
        content: Text(
          '${formatFcfa(_amount)} vers ${_country.methods[_method]}\n'
          '+${_country.dial} ${_phone.text.trim()}\n'
          'Titulaire : ${_name.text.trim()}\n\n'
          "Vérifiez bien le numéro : l'argent envoyé sur un mauvais numéro ne peut pas être récupéré.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Modifier')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await affiliateService.requestWithdrawal(
        amount: _amount,
        country: _country.code,
        method: _method,
        msisdn: _phone.text,
        fullName: _name.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Demande envoyée ! Vous serez payé après validation.')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  InputDecoration _field(String label, {String? prefix, IconData? icon}) => InputDecoration(
    labelText: label,
    prefixText: prefix,
    prefixIcon: icon == null ? null : Icon(icon, size: 20),
    filled: true,
    fillColor: const Color(0xFFF4F5F7),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFFF8A00), width: 1.6),
    ),
  );

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textGrey, letterSpacing: .6),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final quick = <int>{
      widget.balance,
      for (final v in const [2000, 5000, 10000, 25000])
        if (v <= widget.balance) v,
    }.toList()..sort();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: const Color(0xFFDADCE0), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            // En-tête : montant choisi, en grand.
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF241433), Color(0xFF1A1A2E)],
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Vous retirez', style: TextStyle(color: Colors.white60, fontSize: 12)),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatFcfa(_amount),
                            style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          'Solde : ${formatFcfa(widget.balance)}',
                          style: const TextStyle(color: Color(0xFFFFB066), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFFF8A00), Color(0xFFFF3D57)]),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.call_made_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _sectionTitle('MONTANT'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in quick)
                  ChoiceChip(
                    label: Text(v == widget.balance ? 'Tout • ${formatFcfa(v)}' : formatFcfa(v)),
                    selected: _amount == v,
                    onSelected: _busy ? null : (_) => setState(() => _amount = v),
                    selectedColor: const Color(0xFFFFE6CC),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _amount == v ? const Color(0xFFE8590C) : AppColors.textDark,
                    ),
                    side: BorderSide(color: _amount == v ? const Color(0xFFFF8A00) : const Color(0xFFE3E5E8)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    showCheckmark: false,
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _sectionTitle('PAYS'),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in kPayoutCountries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.name),
                        selected: _country.code == c.code,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() {
                                _country = c;
                                _method = c.methods.keys.first;
                              }),
                        selectedColor: AppColors.textDark,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _country.code == c.code ? Colors.white : AppColors.textDark,
                        ),
                        side: const BorderSide(color: Color(0xFFE3E5E8)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        showCheckmark: false,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _sectionTitle('MOBILE MONEY'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final m in _country.methods.entries) _operatorTile(m.key, m.value)],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: _sectionTitle('COMPTE QUI REÇOIT')),
                if (_remembered)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 14, color: AppColors.success),
                        SizedBox(width: 4),
                        Text(
                          'Rempli automatiquement',
                          style: TextStyle(fontSize: 11, color: AppColors.success, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            TextField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: _field('Numéro mobile money', prefix: '+${_country.dial} ', icon: Icons.phone_iphone_rounded),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              decoration: _field('Nom du titulaire du compte', icon: Icons.person_rounded),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.fail.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.fail, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.fail, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _busy
                        ? const [Color(0xFFBDBDBD), Color(0xFF9E9E9E)]
                        : const [Color(0xFFFF8A00), Color(0xFFFF3D57)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _busy ? null : _submit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                            )
                          : Text(
                              'Retirer ${formatFcfa(_amount)}',
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.shield_rounded, size: 14, color: AppColors.textGrey),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Chaque retrait est vérifié par l\'équipe N23 avant envoi.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _operatorTile(String code, String label) {
    final selected = _method == code;
    final color = _operatorColor(label);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _busy ? null : () => setState(() => _method = code),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.10) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color : const Color(0xFFE3E5E8), width: selected ? 1.8 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Text(
                label.substring(0, 1),
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            if (selected) ...[const SizedBox(width: 6), Icon(Icons.check_circle_rounded, size: 16, color: color)],
          ],
        ),
      ),
    );
  }
}
