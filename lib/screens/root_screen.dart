import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../auth/user_role.dart';
import '../l10n/locale_controller.dart';
import '../services/referral_link.dart';
import '../services/update_checker.dart';
import '../services/vip_controller.dart';
import '../models/match_model.dart';
import '../theme/app_theme.dart';
import '../widgets/android_app_banner.dart';
import '../widgets/app_drawer.dart';
import '../widgets/main_bottom_nav.dart';
import '../widgets/notifications_sheet.dart';
import 'announcements_screen.dart';
import 'code_promo_screen.dart';
import '../services/push_service.dart';
import 'main_menu_screen.dart';
import 'vip_paywall.dart';

/// App root: hosts the 4-tab bottom navigation (GRATUIT / CODE PROMO / VIP /
/// ANNONCES).
///
/// GRATUIT and VIP both show the categories menu, but VIP includes the
/// exclusive "DÉFI MONTANT" category; CODE PROMO is an empty placeholder
/// until its content is designed; ANNONCES is the community feed where users
/// publish posts that others can reply to and react to.
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  MainTab _selectedTab = MainTab.gratuit;

  /// Onglets déjà ouverts : les autres ne sont construits qu'au premier
  /// toucher (démarrage plus léger, changement d'onglet plus rapide).
  final Set<MainTab> _opened = {MainTab.gratuit};

  void _select(MainTab tab) => setState(() {
    _selectedTab = tab;
    _opened.add(tab);
  });

  static const List<MainTab> _tabOrder = MainTab.values;

  @override
  void initState() {
    super.initState();
    tabRequest.addListener(_onTabRequest);
    // Tell the user when a newer version of the app is available.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context);
      pushService.start(context);
      _applyReferralLink();
    });
  }

  /// Arrivé par un lien de parrainage : le code est appliqué au compte.
  Future<void> _applyReferralLink() async {
    final outcome = await ReferralLink.applyPending();
    if (outcome == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(
          outcome.applied
              ? 'Parrainage activé avec le code ${outcome.code} 🎉'
              : 'Lien de parrainage ${outcome.code} : ${outcome.message}',
        ),
      ),
    );
  }

  void _onTabRequest() {
    final tab = tabRequest.value;
    if (tab == null) return;
    tabRequest.value = null;
    if (mounted) _select(tab);
  }

  @override
  void dispose() {
    tabRequest.removeListener(_onTabRequest);
    super.dispose();
  }

  // Deliberately NOT const: these widgets must be rebuilt (not reused as
  // identical instances) whenever RootScreen rebuilds — e.g. on a language
  // change — otherwise Flutter's element diffing sees `oldWidget == newWidget`
  // and skips rebuilding their subtree entirely, leaving stale translated
  // text on screen until something else (a tab switch, a hot restart)
  // happens to touch them. Their State (scroll position, repository data,
  // etc.) is still preserved across these rebuilds since type+key match.
  List<Widget> _tabBodies() => [
    for (final tab in _tabOrder)
      if (!_opened.contains(tab))
        const SizedBox.shrink()
      else
        // Un onglet caché ne fait tourner aucune animation.
        TickerMode(
          enabled: tab == _selectedTab,
          child: switch (tab) {
            MainTab.gratuit => MainMenuScreen(key: const ValueKey('gratuit'), categories: mockGratuitCategories),
            MainTab.codePromo => CodePromoScreen(),
            MainTab.vip => const _VipTab(),
            MainTab.annonces => AnnouncementsScreen(),
          },
        ),
  ];

  @override
  Widget build(BuildContext context) {
    // Subscribes directly to the language controller instead of relying on
    // an ancestor rebuild to reach this State — a pushed/cached route or a
    // Scaffold-managed overlay (like the drawer) won't reliably propagate
    // one, which is exactly why a language change used to need a manual
    // page refresh to show up.
    return ListenableBuilder(
      listenable: appLocale,
      builder: (context, _) {
        return Scaffold(
          drawer: AppDrawer(onGoHome: () => _select(MainTab.gratuit)),
          body: Column(
            children: [
              const _TopBar(),
              const AndroidAppBanner(),
              Expanded(
                child: IndexedStack(index: _tabOrder.indexOf(_selectedTab), children: _tabBodies()),
              ),
            ],
          ),
          bottomNavigationBar: MainBottomNav(
            selectedTab: _selectedTab,
            onTabSelected: _select,
          ),
        );
      },
    );
  }
}

/// The VIP tab: the VIP categories once VIP is active (activation key or
/// admin), otherwise the paywall.
class _VipTab extends StatelessWidget {
  const _VipTab();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([vipController, authController, appLocale]),
      builder: (context, _) {
        final unlocked = vipController.isVip || authController.role == UserRole.admin;
        return unlocked
            ? MainMenuScreen(key: const ValueKey('vip'), categories: mockVipCategories)
            : const VipPaywall();
      },
    );
  }
}

/// Persistent header with the hamburger menu (opens [AppDrawer]) and a
/// notifications entry point.
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: AppColors.screenBackground,
        child: Row(
          children: [
            IconButton(
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu_rounded),
              color: AppColors.textDark,
            ),
            const Spacer(),
            IconButton(
              onPressed: () => showNotificationsSheet(context),
              icon: Badge(
                backgroundColor: AppColors.fail,
                smallSize: 9,
                child: const Icon(Icons.notifications_none_rounded),
              ),
              color: AppColors.textDark,
            ),
          ],
        ),
      ),
    );
  }
}
