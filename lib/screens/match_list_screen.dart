import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/match_model.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_bottom_nav.dart';
import '../widgets/match_prediction_card.dart';
import '../widgets/pro_locked_card.dart';
import '../widgets/rtl_icons.dart';

/// Lists the matches/predictions for one category, with a "RÉCENT" /
/// "HISTORIQUE" toggle backed by two independent data sets.
class MatchListScreen extends StatefulWidget {
  final String categoryTitle;
  final List<MatchModel> recentMatches;
  final String recentDateLabel;
  final List<MatchModel> historiqueMatches;
  final String historiqueDateLabel;

  /// Booking code of the current slip. Empty = nothing is displayed.
  final String bookmaker;
  final String bookingCode;

  /// Free users browsing a VIP category: only HISTORIQUE shows results,
  /// RÉCENT is locked.
  final bool historyOnly;

  const MatchListScreen({
    super.key,
    required this.categoryTitle,
    required this.recentMatches,
    required this.recentDateLabel,
    required this.historiqueMatches,
    required this.historiqueDateLabel,
    this.bookmaker = '',
    this.bookingCode = '',
    this.historyOnly = false,
  });

  @override
  State<MatchListScreen> createState() => _MatchListScreenState();
}

class _MatchListScreenState extends State<MatchListScreen> {
  late MatchListTab _tab =
      widget.historyOnly ? MatchListTab.historique : MatchListTab.recent;

  bool get _isRecent => _tab == MatchListTab.recent;

  List<MatchModel> get _matches =>
      _isRecent ? widget.recentMatches : widget.historiqueMatches;

  String get _dateLabel =>
      _prettyDate(_isRecent ? widget.recentDateLabel : widget.historiqueDateLabel);

  /// "09.11.2026" -> "09 Nov 2026" (any other text is left as it is).
  static String _prettyDate(String raw) {
    final m = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})').firstMatch(raw);
    if (m == null) return raw;
    const months = [
      'Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'
    ];
    final month = int.parse(m.group(2)!);
    if (month < 1 || month > 12) return raw;
    return '${m.group(1)} ${months[month - 1]} ${m.group(3)}';
  }

  /// The booking-code card shows on RÉCENT only, and only if the admin set one.
  bool get _showBookingCode => _isRecent && widget.bookingCode.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: Column(
          children: [
            _ListHeader(title: widget.categoryTitle, dateLabel: _dateLabel),
            Expanded(
              child: (_isRecent && widget.historyOnly)
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          "Les pronostics du jour sont réservés aux abonnés VIP.\nAbonnez-vous dans l'onglet VIP pour y accéder.\n\nL'historique des résultats reste gratuit.",
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : _matches.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _isRecent
                              ? 'Aucun pronostic pour le moment.\nRevenez bientôt !'
                              : "Aucun historique pour l'instant.",
                          textAlign: TextAlign.center,
                          style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      itemCount: _matches.length + (_showBookingCode ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (_showBookingCode) {
                          if (index == 0) {
                            return _BookingCodeCard(
                              bookmaker: widget.bookmaker,
                              code: widget.bookingCode,
                            );
                          }
                          index -= 1;
                        }
                        final match = _matches[index];
                        if (match.isLocked) {
                          return ProLockedCard(categoryTitle: widget.categoryTitle);
                        }
                        return MatchPredictionCard(match: match);
                      },
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: CustomBottomNav(
        selectedTab: _tab,
        onTabSelected: (tab) => setState(() => _tab = tab),
      ),
    );
  }
}

/// "Code du coupon": the bookmaker and the code to copy and paste there.
class _BookingCodeCard extends StatelessWidget {
  final String bookmaker;
  final String code;

  const _BookingCodeCard({required this.bookmaker, required this.code});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Code copié')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.datePillBackground,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.confirmation_number_rounded, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bookmaker.isEmpty ? 'Code du coupon' : 'Code du coupon • $bookmaker',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  code,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copier'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ListHeader extends StatelessWidget {
  final String title;
  final String dateLabel;

  const _ListHeader({required this.title, required this.dateLabel});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  title,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.screenTitle,
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.datePillBackground,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                dateLabel,
                style: AppTextStyles.chip.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
