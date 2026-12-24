import 'package:flutter/material.dart';

import '../models/match_model.dart';
import '../services/coupons_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/category_art.dart';
import '../widgets/deferred_screen.dart';
import 'casino_screen.dart' deferred as casino;
import 'match_list_screen.dart';
import 'montant_challenge_screen.dart';
import 'vip_paywall.dart';

/// The home screen: a scrollable list of pronostics categories.
class MainMenuScreen extends StatelessWidget {
  final List<MenuCategoryItem> categories;

  /// Free users browsing the VIP categories: results history only.
  final bool historyOnly;

  const MainMenuScreen({
    super.key,
    required this.categories,
    this.historyOnly = false,
  });

  /// Builds the list screen for a category. "RÉCENT" shows the pending
  /// coupons and "HISTORIQUE" the finished ones. They come from Firestore
  /// (published by the admin, see AdminCouponsScreen) and update live.
  /// Gratuit and VIP categories have separate coupons (the VIP title carries
  /// the " VIP" suffix).
  Widget _screenFor(String title) {
    final displayTitle = categoryDisplayTitle(title);
    return ListenableBuilder(
      listenable: couponsRepository,
      builder: (context, _) {
        final coupons = couponsRepository.categoryCoupons(title);
        return MatchListScreen(
          categoryTitle: displayTitle,
          recentMatches: coupons.recent,
          recentDateLabel: coupons.recentDateLabel,
          historiqueMatches: coupons.history,
          historiqueDateLabel: coupons.historyDateLabel,
          bookmaker: coupons.bookmaker,
          bookingCode: coupons.bookingCode,
          historyOnly: historyOnly,
        );
      },
    );
  }

  /// Strips the "VIP" suffix so a VIP category matches its GRATUIT case.
  String _baseTitle(String title) =>
      title.endsWith(' VIP') ? title.substring(0, title.length - 4) : title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          itemCount: categories.length,
          separatorBuilder: (_, _) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final item = categories[index];
            final base = _baseTitle(item.title);
            return IllustratedTile(
              title: base == 'CASINO'
                  ? 'CASINO'
                  : categoryDisplayTitle(item.title),
              icon: item.icon,
              iconColor: item.iconColor,
              art: categoryArt(base),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => switch (base) {
                      // Casino : réservé aux membres VIP (sinon, page d'abonnement).
                      'CASINO' =>
                        historyOnly
                            ? const VipPaywall()
                            : DeferredScreen(
                                load: casino.loadLibrary,
                                builder: () => casino.CasinoScreen(),
                              ),
                      'DÉFI MONTANT' => MontantChallengeScreen(
                        historyOnly: historyOnly,
                      ),
                      _ => _screenFor(item.title),
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
