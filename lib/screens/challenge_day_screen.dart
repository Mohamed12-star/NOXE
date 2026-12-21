import 'package:flutter/material.dart';

import '../services/coupons_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/match_prediction_card.dart';
import '../widgets/rtl_icons.dart';

/// The coupons (matches) of one day of the "Défi Montant", published by the
/// admin (Profil > Gérer les coupons > Gérer le DÉFI MONTANT > icône ballon).
class ChallengeDayScreen extends StatelessWidget {
  final String category;
  final int dayNumber;

  const ChallengeDayScreen({super.key, required this.category, required this.dayNumber});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(backIconFor(context), size: 18),
                    color: AppColors.textDark,
                  ),
                  Expanded(
                    child: Text(
                      'JOUR $dayNumber',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.screenTitle,
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: couponsRepository,
                builder: (context, _) {
                  final matches = couponsRepository.allFor(category);
                  if (matches.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'Aucun coupon pour ce jour pour le moment.',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: matches.length,
                    itemBuilder: (context, i) => MatchPredictionCard(match: matches[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
