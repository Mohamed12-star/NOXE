/// Validation des paramètres d'un jeu : erreurs (bloquantes), avertissements
/// (incohérences probables) et informations (valeurs non confirmées).
library;

import '../casino_math/game_catalog.dart';
import '../casino_math/odds_engine.dart';
import '../casino_math/value_status.dart';
import 'casino_data_repository.dart';

enum IssueLevel { error, warning, info }

class SettingIssue {
  final IssueLevel level;
  final String message;

  const SettingIssue(this.level, this.message);

  @override
  String toString() => '${level.name}: $message';
}

List<SettingIssue> validateSettings(CasinoGameSettings s, GameSheet sheet) {
  final out = <SettingIssue>[];
  void err(String m) => out.add(SettingIssue(IssueLevel.error, m));
  void warn(String m) => out.add(SettingIssue(IssueLevel.warning, m));
  void info(String m) => out.add(SettingIssue(IssueLevel.info, m));

  if (s.engine == CasinoEngine.none) {
    info('Aucun moteur : règles INCONNUES.');
    return out;
  }
  if (!(s.rtp > 0.5 && s.rtp < 1)) err('RTP hors de l\'intervalle ]50 % ; 100 %[.');
  if (s.rtpStatus != ValueStatus.official) {
    info('RTP : ${s.rtpStatus.label} (${s.rtpStatus.meaning.toLowerCase()}).');
  }
  if (sheet.rtpVerified && s.rtpOrigin == RtpOrigin.admin && (s.rtp - sheet.rtp!).abs() > 0.005) {
    info('RTP différent de celui de l\'éditeur (${(sheet.rtp! * 100).toStringAsFixed(2)} %) : version propre '
        'à ce bookmaker.');
  }
  if (s.rulesAffectCote && !s.rulesStatus.confirmed) {
    info('Règles : ${s.rulesStatus.label}. ${s.hypothesesForMembers ? 'Cote proposée aux membres.' : 'Cote non '
        'proposée aux membres tant que les règles ne sont pas confirmées.'}');
  }

  switch (s.engine) {
    case CasinoEngine.crash:
      final max = s.maxMultiplier;
      if (max != null && max < 2) warn('Multiplicateur maximal inférieur à ×2 : saisie probablement erronée.');
      if (max != null && s.targets.any((t) => t > max)) {
        warn('Certaines cibles dépassent le multiplicateur maximal (×${max.toStringAsFixed(2)}).');
      }
    case CasinoEngine.apple:
      if (s.rows.isEmpty) err('Aucune rangée.');
      var survival = 1.0;
      for (var i = 0; i < s.rows.length; i++) {
        final r = s.rows[i];
        if (!r.valid) err('Rangée ${i + 1} invalide.');
        survival *= r.survival;
        if (r.multiplier > 0) {
          final implied = r.multiplier * survival;
          if (implied > 1.0001) {
            warn('Rangée ${i + 1} : RTP implicite ${(implied * 100).toStringAsFixed(1)} % > 100 % '
                '(favorable au joueur) : vérifiez la saisie.');
          } else if ((implied - s.rtp).abs() > 0.05) {
            info('Rangée ${i + 1} : RTP implicite ${(implied * 100).toStringAsFixed(1)} %, loin du RTP utilisé.');
          }
        }
        if (i > 0 && r.multiplier > 0 && s.rows[i - 1].multiplier > r.multiplier) {
          warn('Rangée ${i + 1} : multiplicateur inférieur à celui de la rangée précédente.');
        }
      }
    case CasinoEngine.mines:
      if (!s.minesConfig.valid) err('Grille Mines invalide.');
      if (s.mines >= s.cells - 1) warn('Presque toutes les cases sont des mines.');
    case CasinoEngine.odds:
      final c = s.oddsConfig;
      if (!c.ready) err('Règles du jeu incomplètes.');
      for (final b in oddsBets(c)) {
        if (b.impliedRtp > 1.0001) {
          warn('Pari « ${b.label} » : RTP implicite ${(b.impliedRtp * 100).toStringAsFixed(1)} % > 100 % '
              '(favorable au joueur) : vérifiez la saisie.');
        }
      }
      if (c.kind == OddsKind.colors && c.colors.fold<int>(0, (a, x) => a + x.slots) < 2) {
        err('La roue doit compter au moins 2 cases.');
      }
    case CasinoEngine.none:
      break;
  }
  return out;
}

bool hasBlockingIssue(List<SettingIssue> issues) => issues.any((i) => i.level == IssueLevel.error);
