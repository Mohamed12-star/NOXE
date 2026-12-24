import 'package:flutter/material.dart';

import '../models/match_model.dart';
import '../theme/app_theme.dart';
import 'remote_image.dart';

const Color _cardBorder = Color(0xFF1A1A1A);

/// Renders one [MatchModel] in the "PRONOS SÛRS" style: a white card with a
/// dark outline, league (flag/logo + name) with the time chip and star, the
/// two teams with their crest around the result mark, and the bicolor
/// prediction banner (prediction on yellow, odds on green).
class MatchPredictionCard extends StatelessWidget {
  final MatchModel match;
  final VoidCallback? onFavoriteToggle;

  const MatchPredictionCard({super.key, required this.match, this.onFavoriteToggle});

  @override
  Widget build(BuildContext context) {
    final finished = match.status != MatchResultStatus.pending;
    final score = match.parsedScore;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(match: match, onFavoriteToggle: onFavoriteToggle),
          const SizedBox(height: 14),
          _TeamsRow(match: match),
          // A result written in words (not a score like "2-0") goes under the teams.
          if (finished && score == null && match.resultLabel.isNotEmpty) ...[
            const SizedBox(height: 10),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: (match.status == MatchResultStatus.win ? AppColors.success : AppColors.fail).withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Résultat : ${match.resultLabel}',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.teamName.copyWith(
                    color: match.status == MatchResultStatus.win ? AppColors.success : AppColors.fail,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          _PredictionBanner(prediction: match.prediction),
          if (match.analysis.isNotEmpty || match.alternative.isNotEmpty) ...[
            const SizedBox(height: 10),
            _AnalysisSection(match: match),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final MatchModel match;
  final VoidCallback? onFavoriteToggle;

  const _Header({required this.match, this.onFavoriteToggle});

  @override
  Widget build(BuildContext context) {
    final flag = match.flagEmoji.isEmpty
        ? const SizedBox.shrink()
        : Text(match.flagEmoji, style: const TextStyle(fontSize: 20));
    return Row(
      children: [
        if (match.leagueLogoUrl.isNotEmpty)
          RemoteImage(url: match.leagueLogoUrl, size: 28, fallback: flag)
        else if (match.flagEmoji.isNotEmpty)
          flag,
        if (match.leagueLogoUrl.isNotEmpty || match.flagEmoji.isNotEmpty) const SizedBox(width: 8),
        // The competition name is always shown in full.
        Expanded(child: Text(match.leagueName, style: AppTextStyles.leagueName)),
        const SizedBox(width: 8),
        _StatusChip(status: match.status, time: match.time),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: onFavoriteToggle,
          child: const Icon(Icons.star_border_rounded, color: Color(0xFFFFB300), size: 26),
        ),
      ],
    );
  }
}

/// Light chip with the kick-off time: a green check once the match is
/// settled, a clock while it is still pending.
class _StatusChip extends StatelessWidget {
  final MatchResultStatus status;
  final String time;

  const _StatusChip({required this.status, required this.time});

  @override
  Widget build(BuildContext context) {
    final finished = status != MatchResultStatus.pending;
    final color = finished ? AppColors.success : AppColors.primaryDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(finished ? Icons.check_rounded : Icons.access_time_rounded, size: 14, color: color),
          if (time.isNotEmpty) ...[
            const SizedBox(width: 4),
            Text(time, style: AppTextStyles.chip.copyWith(color: const Color(0xFF555B63))),
          ],
        ],
      ),
    );
  }
}

class _TeamsRow extends StatelessWidget {
  final MatchModel match;

  const _TeamsRow({required this.match});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _TeamColumn(team: match.homeTeam)),
        // Aligned with the crests, not with the (variable) team names.
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _ScoreBlock(match: match),
        ),
        Expanded(child: _TeamColumn(team: match.awayTeam)),
      ],
    );
  }
}

/// The team's crest when we have one, otherwise a circle with its initials.
class _TeamLogo extends StatelessWidget {
  final TeamModel team;

  const _TeamLogo({required this.team});

  @override
  Widget build(BuildContext context) {
    final initialsAvatar = CircleAvatar(
      radius: 26,
      backgroundColor: team.logoColor.withValues(alpha: 0.12),
      child: Text(team.initials, style: AppTextStyles.teamName.copyWith(color: team.logoColor)),
    );
    if (team.logoUrl.isEmpty) return SizedBox(height: 52, child: initialsAvatar);
    return RemoteImage(url: team.logoUrl, size: 52, fallback: initialsAvatar);
  }
}

class _TeamColumn extends StatelessWidget {
  final TeamModel team;

  const _TeamColumn({required this.team});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TeamLogo(team: team),
        const SizedBox(height: 6),
        // The full team name is shown (it wraps on several lines if needed).
        Text(team.name, textAlign: TextAlign.center, style: AppTextStyles.teamName),
      ],
    );
  }
}

/// Result mark between the teams: ✓ (won), ✗ (lost) or a clock (pending),
/// with the score on each side when the result was typed as "2-0".
class _ScoreBlock extends StatelessWidget {
  final MatchModel match;

  const _ScoreBlock({required this.match});

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color color;
    switch (match.status) {
      case MatchResultStatus.win:
        icon = Icons.check_rounded;
        color = AppColors.success;
        break;
      case MatchResultStatus.loss:
        icon = Icons.close_rounded;
        color = AppColors.fail;
        break;
      case MatchResultStatus.pending:
        icon = Icons.access_time_rounded;
        color = AppColors.primaryDark;
        break;
    }
    final score = match.status == MatchResultStatus.pending ? null : match.parsedScore;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (score != null) ...[Text('${score.$1}', style: AppTextStyles.score), const SizedBox(width: 8)],
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
          if (score != null) ...[const SizedBox(width: 8), Text('${score.$2}', style: AppTextStyles.score)],
        ],
      ),
    );
  }
}

class _PredictionBanner extends StatelessWidget {
  final PredictionModel prediction;

  const _PredictionBanner({required this.prediction});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      // The banner grows with the text: the whole prediction is always
      // readable, on any screen width (no "Deux équipes mar…").
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 42),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 8,
                child: Container(
                  color: AppColors.primary,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text(prediction.label, textAlign: TextAlign.center, style: AppTextStyles.predictionLabel),
                ),
              ),
              Expanded(
                flex: 2,
                child: Container(
                  color: AppColors.success,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(prediction.oddsLabel, style: AppTextStyles.odds),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Analyse VIP dépliable : confiance, analyse détaillée et pari de secours.
class _AnalysisSection extends StatefulWidget {
  final MatchModel match;

  const _AnalysisSection({required this.match});

  @override
  State<_AnalysisSection> createState() => _AnalysisSectionState();
}

class _AnalysisSectionState extends State<_AnalysisSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF7F2FB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE6D6F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.insights_rounded, size: 18, color: Color(0xFF8E24AA)),
                  const SizedBox(width: 8),
                  const Text(
                    'Analyse VIP',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF6A1B9A)),
                  ),
                  const SizedBox(width: 10),
                  if (m.confidence > 0)
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= m.confidence ? Icons.star_rounded : Icons.star_outline_rounded,
                        size: 15,
                        color: const Color(0xFFFFB300),
                      ),
                  const Spacer(),
                  Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: const Color(0xFF8E24AA)),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (m.analysis.isNotEmpty)
                    Text(m.analysis, style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.textDark)),
                  if (m.alternative.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.shield_rounded, size: 16, color: AppColors.success),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(
                                  text: 'Pari de secours : ',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                TextSpan(text: m.alternative),
                              ],
                            ),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
