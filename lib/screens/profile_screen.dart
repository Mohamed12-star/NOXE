import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../auth/user_role.dart';
import '../l10n/locale_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/main_bottom_nav.dart';
import '../widgets/deferred_screen.dart';
import '../widgets/rtl_icons.dart';
import '../services/vip_controller.dart';
import 'admin_community_screen.dart' deferred as community;
import 'admin_ai_coupons_screen.dart' deferred as ai;
import 'admin_casino_screen.dart' deferred as casino;
import 'admin_coupons_screen.dart' deferred as coupons;
import 'admin_update_screen.dart' deferred as update;
import 'admin_keys_screen.dart' deferred as keys;
import 'admin_withdrawals_screen.dart' deferred as withdrawals;
import 'admin_login_screen.dart';
import 'support_screen.dart';

/// "Mon profil" screen, opened from the drawer — shows the signed-in
/// Google account and lets the user sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  String _planLabel(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return tr('profile_admin');
      case UserRole.vip:
        return tr('profile_planVip');
      case UserRole.free:
        return tr('profile_planFree');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([authController, vipController]),
      builder: (context, _) {
        final user = authController.currentUser;
        // A customer with an active activation key shows as VIP.
        final role =
            (authController.role == UserRole.free && vipController.isVip)
            ? UserRole.vip
            : authController.role;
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
                      // Accès admin caché : appui long sur le titre.
                      child: GestureDetector(
                        onLongPress: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AdminLoginScreen(),
                          ),
                        ),
                        child: Text(
                          tr('profile_title'),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.screenTitle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  child: ClipOval(
                    child: user?.photoURL != null
                        ? Image.network(
                            user!.photoURL!,
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 88,
                            height: 88,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFF8A00), Color(0xFFFF3D57)],
                              ),
                            ),
                            child: Text(
                              (user?.displayName?.isNotEmpty ?? false)
                                  ? user!.displayName![0].toUpperCase()
                                  : 'N',
                              style: AppTextStyles.screenTitle.copyWith(
                                color: Colors.white,
                                fontSize: 36,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  user?.displayName ?? tr('profile_name'),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.screenTitle.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardDecoration(radius: 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _planLabel(role),
                              style: AppTextStyles.leagueName.copyWith(
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            // The "discover VIP" pitch only makes sense for free users.
                            if (role == UserRole.free)
                              Text(
                                tr('profile_planDescription'),
                                style: AppTextStyles.chip.copyWith(
                                  color: AppColors.textGrey,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (role == UserRole.free) ...[
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: () {
                            // Back to the main screen, on the VIP tab.
                            Navigator.of(context).maybePop();
                            tabRequest.value = MainTab.vip;
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(tr('profile_viewVip')),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _InfoTile(
                  icon: Icons.workspace_premium_outlined,
                  iconBg: const Color(0xFFFFF3D6),
                  iconColor: const Color(0xFFFFA726),
                  title: tr('profile_subscription'),
                  value: _planLabel(role),
                ),
                if (user != null) ...[
                  _InfoTile(
                    icon: Icons.mail_outline_rounded,
                    iconBg: const Color(0xFFE3EEFD),
                    iconColor: const Color(0xFF3B82F6),
                    title: tr('profile_email'),
                    value: user.email ?? tr('profile_emailPlaceholder'),
                  ),
                  _InfoTile(
                    icon: Icons.vpn_key_outlined,
                    iconBg: const Color(0xFFEFF6D9),
                    iconColor: const Color(0xFF9CCC3C),
                    title: tr('profile_loginMethod'),
                    value:
                        user.providerData.any(
                          (p) => p.providerId == 'google.com',
                        )
                        ? 'Google'
                        : 'E-mail',
                  ),
                ],
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SupportScreen()),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 14,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFEDEDED)),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: AppColors.textDark,
                          size: 20,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            tr('profile_helpCenter'),
                            style: AppTextStyles.categoryTitle,
                          ),
                        ),
                        Icon(
                          chevronIconFor(context),
                          color: AppColors.textGrey,
                        ),
                      ],
                    ),
                  ),
                ),
                if (authController.role == UserRole.admin) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: update.loadLibrary,
                          builder: () => update.AdminUpdateScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.system_update_rounded,
                            color: AppColors.textDark,
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Publier une mise à jour',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: ai.loadLibrary,
                          builder: () => ai.AdminAiCouponsScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            color: Color(0xFFE8590C),
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Créer les pronostics du jour (IA)',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: casino.loadLibrary,
                          builder: () => casino.AdminCasinoScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.casino_outlined,
                            color: Color(0xFF4A90E2),
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Gérer le Casino',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: coupons.loadLibrary,
                          builder: () => coupons.AdminCouponsScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.sports_soccer_rounded,
                            color: AppColors.textDark,
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Gérer les coupons',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: keys.loadLibrary,
                          builder: () => keys.AdminKeysScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.vpn_key_outlined,
                            color: AppColors.textDark,
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Générer des clés VIP',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: withdrawals.loadLibrary,
                          builder: () => withdrawals.AdminWithdrawalsScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.payments_outlined,
                            color: AppColors.textDark,
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Retraits des parrains',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DeferredScreen(
                          load: community.loadLibrary,
                          builder: () => community.AdminCommunityScreen(),
                        ),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEDEDED)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lightbulb_outline_rounded,
                            color: AppColors.textDark,
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Idées et preuves code N23',
                              style: AppTextStyles.categoryTitle,
                            ),
                          ),
                          Icon(
                            chevronIconFor(context),
                            color: AppColors.textGrey,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (user != null)
                  InkWell(
                    onTap: authController.signOut,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.logout_rounded,
                            color: AppColors.fail,
                            size: 20,
                          ),
                          const SizedBox(width: 14),
                          Text(
                            tr('profile_signOut'),
                            style: AppTextStyles.categoryTitle.copyWith(
                              color: AppColors.fail,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String value;

  const _InfoTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
                const SizedBox(height: 2),
                Text(
                  value,
                  style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
