import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../models/challenge_model.dart';
import '../services/challenge_repository.dart';
import 'challenge_day_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/challenge_day_card.dart';
import '../widgets/challenge_overview_card.dart';
import '../widgets/custom_bottom_nav.dart';
import '../widgets/rtl_icons.dart';
import '../widgets/push_once.dart';

/// "DÉFI MONTANT" — a stake-growth challenge screen.
///
/// RÉCENT shows the active challenge (day 1 in progress); HISTORIQUE shows
/// a past challenge close to completion.
class MontantChallengeScreen extends StatefulWidget {
  /// Free users: history only (the running challenge is for VIP).
  final bool historyOnly;

  const MontantChallengeScreen({super.key, this.historyOnly = false});

  @override
  State<MontantChallengeScreen> createState() => _MontantChallengeScreenState();
}

class _MontantChallengeScreenState extends State<MontantChallengeScreen> {
  late MatchListTab _tab = widget.historyOnly ? MatchListTab.historique : MatchListTab.recent;

  ChallengeModel? get _challenge =>
      challengeRepository.challengeFor(_tab == MatchListTab.recent ? 'recent' : 'history');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: Column(
          children: [
            const _Header(),
            Expanded(
              child: ListenableBuilder(
                listenable: challengeRepository,
                builder: (context, _) {
                  final challenge = _challenge;
                  if (widget.historyOnly && _tab == MatchListTab.recent) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          "Le défi en cours est réservé aux abonnés VIP.\nL'historique reste gratuit.",
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  if (challenge == null) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('Aucun défi pour le moment.', textAlign: TextAlign.center),
                      ),
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    children: [
                      ChallengeOverviewCard(challenge: challenge),
                      const SizedBox(height: 16),
                      ChallengeProgressCard(challenge: challenge),
                      const SizedBox(height: 24),
                      Text(tr('montant_results'), style: AppTextStyles.screenTitle.copyWith(fontSize: 17)),
                      const SizedBox(height: 14),
                      GridView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        // Fixed row height (not an aspect ratio) so the content
                        // never overflows regardless of screen width.
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          mainAxisExtent: 160,
                        ),
                        children: challenge.days
                            .map(
                              (day) => GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => pushOnce(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChallengeDayScreen(
                                      dayNumber: day.dayNumber,
                                      category: ChallengeRepository.dayCategory(
                                        _tab == MatchListTab.recent ? 'recent' : 'history',
                                        day.dayNumber,
                                      ),
                                    ),
                                  ),
                                ),
                                child: ChallengeDayCard(day: day),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: CustomBottomNav(selectedTab: _tab, onTabSelected: (tab) => setState(() => _tab = tab)),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(backIconFor(context), size: 24),
            color: AppColors.textDark,
          ),
          Expanded(
            child: Text(tr('montant_title'), textAlign: TextAlign.center, style: AppTextStyles.screenTitle),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}
