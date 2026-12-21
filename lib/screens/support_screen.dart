import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/locale_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';

/// "SUPPORT" screen — contact channels and the partnership request.
///
/// No real WhatsApp/Telegram/email links are wired up yet (that needs the
/// actual contact handles/URLs), so every tile just closes with a
/// "coming soon" snackbar.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  static const _telegramSupportUrl = 'https://t.me/Nikiena';

  /// Numéro WhatsApp du support (indicatif Burkina Faso +226, sans « + » ni espaces).
  static const _whatsappNumber = '22602100114';
  static const _whatsappUrl = 'https://wa.me/$_whatsappNumber';
  static final _whatsappPartnerUrl =
      'https://wa.me/$_whatsappNumber?text=${Uri.encodeComponent('Bonjour, je souhaite devenir partenaire N23 Pronos.')}';
  static const _telegramChannelUrl = 'https://t.me/n23pronos';

  /// E-mail de contact du support.
  static const _emailUrl = 'mailto:wendsdigitaloasis@gmail.com?subject=Support%20N23%20Pronos';

  /// Lien d'invitation du canal WhatsApp (https://whatsapp.com/channel/...).
  /// Tant qu'il est vide, le bouton affiche « bientôt disponible ».
  static const _whatsappChannelUrl = 'https://whatsapp.com/channel/0029VarWA7h4o7qTGnPJEp1r';

  /// Opens [url] in Telegram (or the browser if Telegram isn't installed).
  Future<void> _openLink(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text(tr('support_openFailed'))));
    }
  }

  void _comingSoon(BuildContext context, String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('comingSoon', {'label': label}))),
    );
  }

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
                  child: Text(
                    tr('support_title'),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.screenTitle,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
              child: Text(tr('support_contactUs'), style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            ),
            _SupportTile(
              icon: Icons.chat_bubble_outline_rounded,
              iconBg: const Color(0xFFDFF7E9),
              iconColor: const Color(0xFF22B573),
              title: tr('support_whatsapp'),
              subtitle: tr('support_whatsappSubtitle'),
              onTap: () => _openLink(context, _whatsappUrl),
            ),
            _SupportTile(
              icon: Icons.send_rounded,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('support_telegram'),
              subtitle: tr('support_telegramSubtitle'),
              onTap: () => _openLink(context, _telegramSupportUrl),
            ),
            _SupportTile(
              icon: Icons.mail_outline_rounded,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('support_email'),
              subtitle: tr('support_emailSubtitle'),
              onTap: () => _openLink(context, _emailUrl),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
              child: Text(tr('support_importantLinks'), style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            ),
            _SupportTile(
              icon: Icons.chat_bubble_outline_rounded,
              iconBg: const Color(0xFFDFF7E9),
              iconColor: const Color(0xFF22B573),
              title: tr('support_whatsappChannel'),
              subtitle: tr('support_whatsappChannelSubtitle'),
              onTap: () => _whatsappChannelUrl.isEmpty
                  ? _comingSoon(context, tr('support_whatsappChannel'))
                  : _openLink(context, _whatsappChannelUrl),
            ),
            _SupportTile(
              icon: Icons.campaign_rounded,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('support_telegramGroup'),
              subtitle: tr('support_telegramGroupSubtitle'),
              onTap: () => _openLink(context, _telegramChannelUrl),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
              child: Text(tr('support_becomePartner'), style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            ),
            _SupportTile(
              icon: Icons.handshake_outlined,
              iconBg: const Color(0xFFEDE7F6),
              iconColor: const Color(0xFF7E57C2),
              title: tr('support_partnerRequest'),
              subtitle: tr('support_partnerRequestSubtitle'),
              onTap: () => _openLink(context, _whatsappPartnerUrl),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SupportTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFEDEDED))),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.categoryTitle.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTextStyles.chip.copyWith(color: AppColors.textGrey)),
                ],
              ),
            ),
            Icon(Icons.north_east_rounded, color: iconColor, size: 18),
          ],
        ),
      ),
    );
  }
}
