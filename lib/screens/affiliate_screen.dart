import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/vip_plans.dart';
import '../services/affiliate_service.dart';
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

  String _shareText(String code) =>
      "Je te conseille N23 Pronos pour les pronostics foot ⚽🔥\n"
      "Télécharge l'app : $_downloadUrl\n"
      "Puis entre mon code de parrainage $code dans Menu > Parrainage & gains.";

  void _copy(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copié !')));
  }

  Future<void> _shareWhatsApp(String code) async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_shareText(code))}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      Clipboard.setData(ClipboardData(text: _shareText(code)));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message copié : collez-le où vous voulez.')),
      );
    }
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
                onCopy: () => _copy(wallet.code),
                onShare: () => _shareWhatsApp(wallet.code),
              ),
              const SizedBox(height: 14),
              _WalletCard(wallet: wallet),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _Stat(label: 'Filleuls inscrits', value: '${wallet.referredCount}')),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat(label: 'Filleuls VIP', value: '${wallet.paidReferrals}')),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat(label: 'Gains totaux', value: formatFcfa(wallet.totalEarned))),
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
  final VoidCallback onCopy;
  final VoidCallback onShare;

  const _CodeCard({required this.code, required this.onCopy, required this.onShare});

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
          const Text('MON CODE DE PARRAINAGE',
              style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
          const SizedBox(height: 6),
          SelectableText(
            code,
            style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 4),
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
                  onPressed: onCopy,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copier'),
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

class _WalletCard extends StatelessWidget {
  final AffiliateWallet wallet;

  const _WalletCard({required this.wallet});

  @override
  Widget build(BuildContext context) {
    final canWithdraw = wallet.balance >= kMinWithdrawal;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primaryDark),
              const SizedBox(width: 8),
              Text('Mon portefeuille', style: AppTextStyles.categoryTitle),
            ],
          ),
          const SizedBox(height: 10),
          Text(formatFcfa(wallet.balance), style: AppTextStyles.screenTitle.copyWith(fontSize: 28)),
          const Text('Solde disponible', style: TextStyle(color: AppColors.textGrey, fontSize: 12)),
          if (wallet.held > 0 || wallet.totalWithdrawn > 0) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (wallet.held > 0) 'En cours de retrait : ${formatFcfa(wallet.held)}',
                if (wallet.totalWithdrawn > 0) 'Déjà retiré : ${formatFcfa(wallet.totalWithdrawn)}',
              ].join('   •   '),
              style: const TextStyle(color: AppColors.textGrey, fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: canWithdraw ? () => showWithdrawSheet(context, wallet.balance) : null,
              icon: const Icon(Icons.call_made_rounded, size: 18),
              label: Text(canWithdraw ? 'Retirer mes gains' : 'Retrait dès ${formatFcfa(kMinWithdrawal)}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.textDark,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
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
          Text(label, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textGrey, fontSize: 11)),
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
                child: Text(n, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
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
          step('1', 'Partagez votre code à vos amis.'),
          step('2', 'Ils entrent votre code dans « Parrainage & gains » avant leur premier abonnement.'),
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
                      decoration: const InputDecoration(
                        hintText: 'CODE',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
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
                Text(_error!, style: const TextStyle(color: AppColors.fail, fontWeight: FontWeight.w600)),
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
                          Text('${w.methodLabel} • ${w.msisdn}',
                              style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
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
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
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
                    [
                      if (e.fromName != null) e.fromName!,
                      if (e.createdAt != null) _date(e.createdAt!),
                    ].join(' • '),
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

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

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

class _WithdrawSheetState extends State<_WithdrawSheet> {
  PayoutCountry _country = kPayoutCountries.first;
  late String _method = _country.methods.keys.first;
  late final _amount = TextEditingController(text: '${widget.balance}');
  final _phone = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'\D'), ''));
    if (amount == null || amount < kMinWithdrawal) {
      setState(() => _error = 'Le retrait minimum est de ${formatFcfa(kMinWithdrawal)}.');
      return;
    }
    if (amount > widget.balance) {
      setState(() => _error = 'Solde insuffisant.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer le retrait ?'),
        content: Text(
          '${formatFcfa(amount)} vers ${_country.methods[_method]} '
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
        amount: amount,
        country: _country.code,
        method: _method,
        msisdn: _phone.text,
        fullName: _name.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demande envoyée ! Vous serez payé après validation.')),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Retirer mes gains', style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
            const SizedBox(height: 4),
            Text('Solde disponible : ${formatFcfa(widget.balance)}',
                style: const TextStyle(color: AppColors.textGrey)),
            const SizedBox(height: 16),
            DropdownButtonFormField<PayoutCountry>(
              initialValue: _country,
              decoration: const InputDecoration(labelText: 'Pays', border: OutlineInputBorder()),
              items: [
                for (final c in kPayoutCountries) DropdownMenuItem(value: c, child: Text(c.name)),
              ],
              onChanged: _busy
                  ? null
                  : (c) => setState(() {
                        _country = c!;
                        _method = c.methods.keys.first;
                      }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey(_country.code),
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'Mobile money', border: OutlineInputBorder()),
              items: [
                for (final m in _country.methods.entries) DropdownMenuItem(value: m.key, child: Text(m.value)),
              ],
              onChanged: _busy ? null : (m) => setState(() => _method = m!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Numéro mobile money',
                prefixText: '+${_country.dial} ',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nom du titulaire du compte',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Montant',
                suffixText: 'FCFA',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: AppColors.fail, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _busy ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.textDark,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Demander le retrait'),
            ),
          ],
        ),
      ),
    );
  }
}
