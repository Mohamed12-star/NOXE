import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../theme/app_theme.dart';
import 'rtl_icons.dart';

/// Notification center opened from the top bar's bell icon, shown full screen.
///
/// There is no push-notification backend wired up yet (that needs a service
/// like Firebase Cloud Messaging); this just shows the latest in-app
/// messages locally so the entry point exists in the UI.
class _NotificationItem {
  final IconData icon;
  final String titleKey;
  final String subtitleKey;

  const _NotificationItem({
    required this.icon,
    required this.titleKey,
    required this.subtitleKey,
  });
}

const List<_NotificationItem> _mockNotifications = [
  _NotificationItem(
    icon: Icons.celebration_rounded,
    titleKey: 'notif1_title',
    subtitleKey: 'notif1_subtitle',
  ),
  _NotificationItem(
    icon: Icons.campaign_rounded,
    titleKey: 'notif2_title',
    subtitleKey: 'notif2_subtitle',
  ),
  _NotificationItem(
    icon: Icons.workspace_premium_rounded,
    titleKey: 'notif3_title',
    subtitleKey: 'notif3_subtitle',
  ),
];

/// Opens the notifications as a full-screen page.
Future<void> showNotificationsSheet(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const _NotificationsScreen()),
  );
}

class _NotificationsScreen extends StatelessWidget {
  const _NotificationsScreen();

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
                      tr('notifications_title'),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.screenTitle,
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _mockNotifications.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final item = _mockNotifications[index];
                  return Container(
                    padding: const EdgeInsets.all(18),
                    decoration: cardDecoration(radius: 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(item.icon, color: AppColors.primary, size: 26),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(item.titleKey),
                                style: AppTextStyles.leagueName.copyWith(fontSize: 17),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                tr(item.subtitleKey),
                                style: AppTextStyles.chip.copyWith(
                                  color: AppColors.textGrey,
                                  fontWeight: FontWeight.w400,
                                  fontSize: 14,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
