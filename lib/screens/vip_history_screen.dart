import 'package:flutter/material.dart';

import '../models/match_model.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';
import 'main_menu_screen.dart';

/// Free for everyone: the results HISTORY of the VIP categories. The pending
/// (RÉCENT) predictions stay VIP-only.
class VipHistoryScreen extends StatelessWidget {
  const VipHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(backIconFor(context), size: 18),
                    color: AppColors.textDark,
                  ),
                  Expanded(
                    child: Text(
                      'HISTORIQUE VIP',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.screenTitle,
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                child: MainMenuScreen(categories: mockVipCategories, historyOnly: true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
