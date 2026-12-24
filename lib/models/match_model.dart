import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';

/// Maps a category's stable (French) identifier to its translation key.
/// Categories exclusive to VIP ('+50 ODDS', 'HT/FT') keep the English
/// betting-term spelling in every language, like "VIP" itself.
const Map<String, String> _categoryTranslationKeys = {
  'PRONOS RECOMMANDÉS': 'cat_pronosRecommandes',
  'PLUS/MOINS DE BUTS': 'cat_plusMoinsDeButs',
  'MATCH SIMPLE': 'cat_matchSimple',
  'TOP 5 DU JOUR': 'cat_top5DuJour',
  'SCORE EXACT': 'cat_scoreExact',
  'BASKETBALL': 'cat_basketball',
  'DÉFI MONTANT': 'cat_defiMontant',
  '+50 ODDS': 'cat_plus50Odds',
  'HT/FT': 'cat_htFt',
};

/// Translates a category's display title (e.g. 'PRONOS RECOMMANDÉS' or its
/// VIP variant 'PRONOS RECOMMANDÉS VIP') into the app's current language.
/// The raw, untranslated title stays the stable identifier used for
/// switch-casing elsewhere (see [MainMenuScreen]) — only the rendered text
/// changes here.
String categoryDisplayTitle(String rawTitle) {
  final isVip = rawTitle.endsWith(' VIP');
  final base = isVip ? rawTitle.substring(0, rawTitle.length - 4) : rawTitle;
  final key = _categoryTranslationKeys[base];
  final translated = key != null ? tr(key) : base;
  return isVip ? '$translated VIP' : translated;
}

/// Outcome of a match, driving the color/icon of the center pastille.
enum MatchResultStatus { win, loss, pending }

/// A single team taking part in a [MatchModel].
class TeamModel {
  final String name;

  /// Short text (initials) shown inside the placeholder logo circle.
  final String initials;

  final Color logoColor;

  /// Optional crest image URL. When missing or failing to load, the initials
  /// circle is shown instead.
  final String logoUrl;

  const TeamModel({required this.name, required this.initials, required this.logoColor, this.logoUrl = ''});
}

/// The recommended bet for a match, shown in the bottom banner of the card.
///
/// The label is stored as a translation key (+ optional args, e.g. the team
/// name) rather than a literal string, so it re-renders in the app's
/// current language. Pass an empty [labelKey] for the locked/no-data case.
class PredictionModel {
  final String labelKey;
  final Map<String, String>? labelArgs;
  final double odds;

  const PredictionModel({required this.labelKey, this.labelArgs, required this.odds});

  String get label => labelKey.isEmpty ? '' : tr(labelKey, labelArgs);

  String get oddsLabel => odds.toStringAsFixed(2);
}

/// A match card entry: two teams, an optional score, and a prediction.
class MatchModel {
  final String id;
  final String leagueName;
  final String flagEmoji;

  /// Optional competition emblem image URL (shown instead of the emoji).
  final String leagueLogoUrl;
  final String time;
  final MatchResultStatus status;
  final TeamModel homeTeam;
  final TeamModel awayTeam;
  final int homeScore;
  final int awayScore;
  final bool isFavorite;
  final PredictionModel prediction;

  /// When true, the card is rendered as a [ProLockedCard] instead.
  final bool isLocked;

  const MatchModel({
    required this.id,
    required this.leagueName,
    required this.flagEmoji,
    this.leagueLogoUrl = '',
    required this.time,
    required this.status,
    required this.homeTeam,
    required this.awayTeam,
    this.homeScore = -1,
    this.awayScore = -1,
    this.isFavorite = false,
    required this.prediction,
    this.isLocked = false,
    this.resultText = '',
    this.analysis = '',
    this.confidence = 0,
    this.alternative = '',
  });

  /// Analyse détaillée (pronostics VIP créés par l'agent IA). Vide = aucune.
  final String analysis;

  /// Confiance de 1 à 5 (0 = non renseignée).
  final int confidence;

  /// Pari de secours plus sûr (VIP). Vide = aucun.
  final String alternative;

  /// Result typed freely by the admin once the prediction is settled
  /// (letters or numbers, e.g. "2-0" or "Victoire de PSG"). Empty = none.
  final String resultText;

  /// The result as two numbers when it was typed like "2-0" (or "2:1"), or came
  /// from the old numeric score; null when it is written in words.
  (int, int)? get parsedScore {
    final m = RegExp(r'^\s*(\d{1,3})\s*[-–:]\s*(\d{1,3})\s*$').firstMatch(resultText);
    if (m != null) return (int.parse(m.group(1)!), int.parse(m.group(2)!));
    if (resultText.trim().isEmpty && hasScore) return (homeScore, awayScore);
    return null;
  }

  /// What to show as the result: the typed text, else the old numeric score.
  String get resultLabel =>
      resultText.trim().isNotEmpty ? resultText.trim() : (hasScore ? '$homeScore-$awayScore' : '');

  /// A score is only shown once the admin typed one (negative = none).
  /// Many predictions are options (e.g. "Plus de 1.5 buts"), not scores.
  bool get hasScore => homeScore >= 0 && awayScore >= 0;
}

/// Menu entry shown on the main menu screen.
class MenuCategoryItem {
  final String title;
  final IconData icon;
  final Color iconColor;

  const MenuCategoryItem({required this.title, required this.icon, required this.iconColor});
}

/// Categories shown on the GRATUIT tab.
const List<MenuCategoryItem> mockGratuitCategories = [
  MenuCategoryItem(title: 'COTE 1,5+', icon: Icons.stadium_rounded, iconColor: Color(0xFF5C6BC0)),
  MenuCategoryItem(title: 'COTE 2+', icon: Icons.shield_rounded, iconColor: Color(0xFF2ECE89)),
  MenuCategoryItem(title: 'COTE 5+', icon: Icons.star_rounded, iconColor: Color(0xFFFFD54F)),
];

/// Categories shown on the VIP tab — everything in GRATUIT (renamed with the
/// "VIP" suffix), plus categories exclusive to VIP members.
const List<MenuCategoryItem> mockVipCategories = [
  MenuCategoryItem(title: 'COTE 1,5+ VIP', icon: Icons.stadium_rounded, iconColor: Color(0xFF5C6BC0)),
  MenuCategoryItem(title: 'COTE 2+ VIP', icon: Icons.shield_rounded, iconColor: Color(0xFF2ECE89)),
  MenuCategoryItem(title: 'COTE 5+ VIP', icon: Icons.star_rounded, iconColor: Color(0xFFFFD54F)),
  MenuCategoryItem(title: 'COTE 50+ VIP', icon: Icons.local_fire_department_rounded, iconColor: Color(0xFFE53935)),
  MenuCategoryItem(title: 'DÉFI MONTANT VIP', icon: Icons.savings_rounded, iconColor: Color(0xFFFFB74D)),
  MenuCategoryItem(title: 'CASINO VIP', icon: Icons.casino_outlined, iconColor: Color(0xFF4A90E2)),
];
