import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/auth_controller.dart';
import '../auth/user_role.dart';
import '../l10n/locale_controller.dart';
import '../screens/affiliate_screen.dart' deferred as affiliate;
import '../screens/community_screen.dart' deferred as community;
import '../screens/privacy_policy_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/terms_of_use_screen.dart';
import '../theme/app_theme.dart';
import 'android_app_banner.dart';
import 'deferred_screen.dart';
import 'language_picker_sheet.dart';
import 'notifications_sheet.dart';
import 'rtl_icons.dart';

/// Side menu opened from the hamburger icon in the top bar.
///
/// [onGoHome] is called (after the drawer closes) to jump back to the
/// GRATUIT tab. Destinations without a real backend yet (site officiel,
/// confidentialité, EULA, Telegram) just close the drawer with a "coming
/// soon" snackbar — there's no CMS/auth to back them. "Langue" is fully
/// functional (see [showLanguagePicker]).
class AppDrawer extends StatelessWidget {
  final VoidCallback onGoHome;

  const AppDrawer({super.key, required this.onGoHome});

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer mon compte ?'),
        content: const Text(
          'Votre profil et votre compte seront supprimés définitivement. '
          'Votre abonnement VIP en cours sera perdu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Supprimer',
              style: TextStyle(color: AppColors.fail),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await authController.deleteAccount();
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    } else {
      navigator.popUntil((route) => route.isFirst);
    }
  }

  String _planLabel(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return tr('profile_admin');
      case UserRole.vip:
        return tr('profile_planVip');
      case UserRole.free:
        return tr('drawer_freeUser');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.screenBackground,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFF8A00), Color(0xFFFF3D57)],
                    ),
                  ),
                  child: Text(
                    'N',
                    style: AppTextStyles.screenTitle.copyWith(
                      color: Colors.white,
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'N23 Pronos',
                        style: AppTextStyles.leagueName.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 3),
                      ListenableBuilder(
                        listenable: authController,
                        builder: (context, _) => Text(
                          _planLabel(authController.role),
                          style: AppTextStyles.chip.copyWith(
                            color: AppColors.textGrey,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            _SectionTitle(tr('drawer_account')),
            _DrawerTile(
              icon: Icons.person_outline_rounded,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('drawer_myProfile'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                );
              },
            ),
            _DrawerTile(
              icon: Icons.card_giftcard_rounded,
              iconBg: const Color(0xFFFFF3D6),
              iconColor: const Color(0xFFFF8A00),
              title: tr('drawer_affiliate'),
              subtitle: tr('drawer_affiliateSubtitle'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DeferredScreen(
                      load: affiliate.loadLibrary,
                      builder: () => affiliate.AffiliateScreen(),
                    ),
                  ),
                );
              },
            ),
            _DrawerTile(
              icon: Icons.lightbulb_outline_rounded,
              iconBg: const Color(0xFFF1E8FF),
              iconColor: const Color(0xFF7C4DFF),
              title: tr('drawer_community'),
              subtitle: tr('drawer_communitySubtitle'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DeferredScreen(
                      load: community.loadLibrary,
                      builder: () => community.CommunityScreen(),
                    ),
                  ),
                );
              },
            ),
            if (isAndroidWeb)
              _DrawerTile(
                icon: Icons.android_rounded,
                iconBg: const Color(0xFFE3F8EC),
                iconColor: const Color(0xFF1E9E5A),
                title: "Télécharger l'app Android",
                subtitle: 'Installer N23 Pronos sur ce téléphone',
                onTap: () {
                  Navigator.of(context).pop();
                  openAndroidDownload();
                },
              ),
            const SizedBox(height: 20),
            _SectionTitle(tr('drawer_preferences')),
            _DrawerTile(
              icon: Icons.language_rounded,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('drawer_language'),
              subtitle:
                  '${appLocale.current.flag} ${appLocale.current.nativeName}',
              onTap: () => showLanguagePicker(context),
            ),
            const SizedBox(height: 20),
            _SectionTitle(tr('drawer_security')),
            _DrawerTile(
              icon: Icons.delete_outline_rounded,
              iconBg: const Color(0xFFFDE4E4),
              iconColor: const Color(0xFFE53935),
              title: tr('drawer_deleteAccount'),
              onTap: () => _confirmDeleteAccount(context),
            ),
            _DrawerTile(
              icon: Icons.notifications_none_rounded,
              iconBg: const Color(0xFFFFF3D6),
              iconColor: const Color(0xFFFFA726),
              title: tr('drawer_notifications'),
              onTap: () {
                Navigator.of(context).pop();
                showNotificationsSheet(context);
              },
            ),
            _DrawerTile(
              icon: Icons.verified_user_outlined,
              iconBg: const Color(0xFFEFF6D9),
              iconColor: const Color(0xFF9CCC3C),
              title: tr('drawer_privacy'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PrivacyPolicyScreen(),
                  ),
                );
              },
            ),
            _DrawerTile(
              icon: Icons.description_outlined,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('drawer_eula'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const TermsOfUseScreen()),
                );
              },
            ),
            const SizedBox(height: 20),
            _SectionTitle(tr('drawer_links')),
            _DrawerTile(
              icon: Icons.groups_outlined,
              iconBg: const Color(0xFFE3EEFD),
              iconColor: const Color(0xFF3B82F6),
              title: tr('drawer_telegram'),
              onTap: () {
                Navigator.of(context).pop();
                launchUrl(
                  Uri.parse('https://t.me/n23pronos'),
                  mode: LaunchMode.externalApplication,
                );
              },
            ),
            _DrawerTile(
              icon: Icons.info_outline_rounded,
              iconBg: const Color(0xFFF1F1F1),
              iconColor: AppColors.textDark,
              title: tr('drawer_about'),
              onTap: () {
                Navigator.of(context).pop();
                showAboutDialog(
                  context: context,
                  applicationName: 'N23 Pronos',
                  applicationVersion: '1.0.0',
                );
              },
            ),
            const SizedBox(height: 12),
            _DrawerTile(
              icon: Icons.home_rounded,
              iconBg: const Color(0xFFDFF7E9),
              iconColor: const Color(0xFF22B573),
              title: tr('drawer_home'),
              subtitle: tr('drawer_homeSubtitle'),
              onTap: () {
                Navigator.of(context).pop();
                onGoHome();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;

  const _SectionTitle(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
      child: Text(
        label,
        style: AppTextStyles.leagueName.copyWith(fontSize: 15),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _DrawerTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    this.subtitle,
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
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.categoryTitle.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: AppTextStyles.chip.copyWith(
                        color: AppColors.textGrey,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(chevronIconFor(context), color: AppColors.textGrey),
          ],
        ),
      ),
    );
  }
}
