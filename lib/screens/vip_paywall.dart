import 'package:flutter/material.dart';

import '../data/vip_plans.dart';
import '../services/api_client.dart';
import '../services/payment_service.dart';
import '../services/vip_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/deferred_screen.dart';
import 'affiliate_screen.dart' deferred as affiliate;
import 'vip_history_screen.dart';

/// Shown in the VIP tab until the user activates a key (or an admin signs in).
class VipPaywall extends StatefulWidget {
  const VipPaywall({super.key});

  @override
  State<VipPaywall> createState() => _VipPaywallState();
}

class _VipPaywallState extends State<VipPaywall> with WidgetsBindingObserver {
  final _keyController = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  bool _hasPending = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPayment(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keyController.dispose();
    super.dispose();
  }

  /// Retour dans l'app après la page de paiement : on vérifie tout de suite.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPayment(silent: true);
  }

  Future<void> _openPayment(VipPlan plan) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await paymentService.startCheckout(plan);
      if (mounted) setState(() => _hasPending = true);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Paiement indisponible pour le moment. Réessayez.'),
        ),
      );
    }
  }

  Future<void> _checkPayment({bool silent = false}) async {
    if (_checking) return;
    final pending = await paymentService.hasPending();
    if (!mounted) return;
    setState(() => _hasPending = pending);
    if (!pending) return;
    setState(() => _checking = true);
    String? message;
    var isError = false;
    try {
      switch (await paymentService.checkPending()) {
        case PaymentCheck.paid:
          message = 'Paiement confirmé : votre VIP est activé !';
        case PaymentCheck.failed:
          message = "Le paiement n'a pas abouti. Vous pouvez réessayer.";
          isError = true;
        case PaymentCheck.pending:
          if (!silent) {
            message = "Paiement pas encore confirmé. Si vous avez payé, patientez une minute puis réessayez.";
          }
        case PaymentCheck.none:
          break;
      }
    } on ApiException catch (e) {
      if (!silent) {
        message = e.message;
        isError = true;
      }
    }
    final stillPending = await paymentService.hasPending();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _hasPending = stillPending;
      if (message != null) {
        _message = message;
        _messageIsError = isError;
      }
    });
  }

  Future<void> _activate() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await vipController.redeem(_keyController.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _messageIsError =
          result.status != RedeemStatus.success &&
          result.status != RedeemStatus.restored;
      switch (result.status) {
        case RedeemStatus.success:
          _message = 'VIP activé pour ${result.days} jours !';
          _keyController.clear();
        case RedeemStatus.restored:
          _message = 'Abonnement VIP restauré !';
          _keyController.clear();
        case RedeemStatus.invalid:
          _message = 'Clé invalide. Vérifiez-la et réessayez.';
        case RedeemStatus.alreadyUsed:
          _message = "Cette clé a déjà été activée sur un autre compte. Une clé ne peut être utilisée qu'une seule fois.";
        case RedeemStatus.expired:
          _message = 'Cet abonnement est terminé. Prenez un nouvel abonnement.';
        case RedeemStatus.signedOut:
          _message = 'Connectez-vous avec votre compte pour activer une clé.';
        case RedeemStatus.network:
          _message = 'Pas de connexion internet. Réessayez.';
        case RedeemStatus.error:
          _message =
              "Activation impossible pour le moment. Réessayez plus tard.";
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  size: 34,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'ACCÈS VIP',
              textAlign: TextAlign.center,
              style: AppTextStyles.screenTitle,
            ),
            const SizedBox(height: 8),
            Text(
              'Débloquez les catégories VIP : Cote 1,5+, Cote 2+, Cote 5+, '
              'Cote 50+ et le Défi Montant.',
              textAlign: TextAlign.center,
              style: AppTextStyles.chip.copyWith(
                color: AppColors.textGrey,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 22),
            ListenableBuilder(
              listenable: paymentService,
              builder: (context, _) => Column(
                children: [
                  for (final plan in kVipPlans) ...[
                    _PlanButton(
                      plan: plan,
                      onTap: paymentService.busy
                          ? null
                          : () => _openPayment(plan),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            Text(
              'Paiement sécurisé par SasPay : Orange Money, Moov, MTN, Wave, carte bancaire...',
              textAlign: TextAlign.center,
              style: AppTextStyles.chip.copyWith(
                color: AppColors.textGrey,
                fontSize: 12,
              ),
            ),
            if (_hasPending) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _checking ? null : () => _checkPayment(),
                icon: _checking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: const Text("J'ai payé : vérifier mon paiement"),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
            if (_message != null && _hasPending) ...[
              const SizedBox(height: 8),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _messageIsError ? AppColors.fail : AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DeferredScreen(
                    load: affiliate.loadLibrary,
                    builder: () => affiliate.AffiliateScreen(),
                  ),
                ),
              ),
              icon: const Icon(Icons.card_giftcard_rounded, size: 18),
              label: const Text(
                'Un ami vous a invité ? Entrez son code de parrainage',
              ),
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const VipHistoryScreen()),
              ),
              icon: const Icon(Icons.history_rounded, size: 18),
              label: const Text("Voir l'historique VIP (gratuit)"),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                foregroundColor: AppColors.textDark,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Après le paiement, votre VIP s’active automatiquement sur votre compte.',
              textAlign: TextAlign.center,
              style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
            ),
            const SizedBox(height: 24),
            Text(
              "J'ai déjà une clé",
              style: AppTextStyles.leagueName.copyWith(fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              "La clé est liée à votre compte : votre abonnement vous suit sur tous "
              "vos téléphones dès que vous vous connectez.",
              style: AppTextStyles.chip.copyWith(
                color: AppColors.textGrey,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _keyController,
              enabled: !_busy,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              onSubmitted: (_) => _activate(),
              decoration: const InputDecoration(
                hintText: 'N23-XXXX-XXXX-XXXX',
                prefixIcon: Icon(Icons.vpn_key_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError ? AppColors.fail : AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy ? null : _activate,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: AppColors.textDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Activer ma clé'),
            ),
            const SizedBox(height: 24),
            Text(
              '18+ — Les pronostics sont donnés à titre indicatif et ne garantissent '
              'aucun gain. Jouez de manière responsable.',
              textAlign: TextAlign.center,
              style: AppTextStyles.chip.copyWith(
                color: AppColors.textGrey,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanButton extends StatelessWidget {
  final VipPlan plan;
  final VoidCallback? onTap;

  const _PlanButton({required this.plan, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    '${plan.days} jours',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (plan.priceLabel.isNotEmpty)
              Text(
                plan.priceLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            const SizedBox(width: 8),
            const Icon(Icons.north_east_rounded, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }
}
