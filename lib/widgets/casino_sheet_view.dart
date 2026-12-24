import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../casino_math/apple_engine.dart';
import '../casino_math/game_catalog.dart';
import '../casino_math/mines_engine.dart';
import '../casino_math/odds_engine.dart';
import '../casino_math/value_status.dart';
import '../services/casino_validation.dart';
import '../services/casino_data_repository.dart';
import '../theme/app_theme.dart';
import 'casino_analysis_view.dart';

// ------------------------------------------------------------ libellés partagés (fiche + tableau de bord)

String engineLabel(CasinoEngine e, [OddsKind? k]) => switch (e) {
      CasinoEngine.crash => 'Crash',
      CasinoEngine.apple => 'Grille par rangées',
      CasinoEngine.mines => 'Mines',
      CasinoEngine.odds => switch (k) {
          OddsKind.dice => 'Dice',
          OddsKind.coinflip => 'Coinflip',
          OddsKind.colors => 'Roue de couleurs',
          OddsKind.thimbles => 'Thimbles',
          OddsKind.custom => 'Paris personnalisés',
          null => 'Tirage unique',
        },
      CasinoEngine.none => 'Sans moteur',
    };

String rtpOriginLabel(RtpOrigin o) => switch (o) {
      RtpOrigin.admin => 'Relevé dans le jeu (admin)',
      RtpOrigin.publisher => 'Page officielle de l\'éditeur',
      RtpOrigin.assumption => 'Hypothèse non vérifiée',
      RtpOrigin.estimated => 'Estimé sur les parties observées',
    };

Color statusColor(ValueStatus s) => switch (s) {
      ValueStatus.official => const Color(0xFF16A34A),
      ValueStatus.calculated => const Color(0xFF2563EB),
      ValueStatus.estimated => const Color(0xFF7C3AED),
      ValueStatus.hypothesis => const Color(0xFFE8590C),
      ValueStatus.unknown => const Color(0xFFDC2626),
    };

/// Pastille de statut d'une valeur (OFFICIELLE, CALCULÉE, ESTIMÉE, HYPOTHÈSE, INCONNUE).
class ValueStatusBadge extends StatelessWidget {
  final ValueStatus status;

  const ValueStatusBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Tooltip(
      message: status.meaning,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(6)),
        child: Text(status.label, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 10.5)),
      ),
    );
  }
}

enum Reliability { high, medium, low }

/// Fiabilité des informations d'un jeu, avec ses raisons. Elle ne mesure PAS
/// une capacité à prédire : seulement la qualité des paramètres et des données.
({Reliability level, List<String> reasons}) reliabilityOf(GameSheet sheet, CasinoGameSettings s, {int? rounds}) {
  final reasons = <String>[];
  var score = 0;
  if (s.engine == CasinoEngine.none) {
    return (level: Reliability.low, reasons: ['Aucun moteur : règles non documentées']);
  }
  switch (s.rtpOrigin) {
    case RtpOrigin.admin:
      score += 2;
      reasons.add('RTP relevé dans le jeu chez ce bookmaker');
    case RtpOrigin.publisher:
      score += 1;
      reasons.add('RTP de l\'éditeur (version de la plateforme non vérifiée)');
    case RtpOrigin.assumption:
      reasons.add('RTP non vérifié (hypothèse de ${pct(s.rtp)})');
    case RtpOrigin.estimated:
      score += 1;
      reasons.add('RTP estimé statistiquement sur les parties observées');
  }
  if (s.rulesAffectCote && !s.rulesStatus.confirmed) {
    reasons.add('Règles du jeu : ${s.rulesStatus.label}');
    score -= 1;
  }
  if (!s.rulesReady) {
    reasons.add('Règles du jeu non renseignées');
    score -= 2;
  }
  if (!sheet.mechanicConfirmed) reasons.add('Mécanique déduite du nom du jeu');
  if (rounds != null && (s.engine == CasinoEngine.crash || s.engine == CasinoEngine.apple)) {
    if (rounds >= 1000) {
      score += 1;
      reasons.add('$rounds parties observées');
    } else {
      reasons.add('$rounds partie(s) observée(s) : moins de 1 000');
    }
  }
  final level = score >= 2 ? Reliability.high : (score >= 1 ? Reliability.medium : Reliability.low);
  return (level: level, reasons: reasons);
}

({String label, Color color}) reliabilityStyle(Reliability r) => switch (r) {
      Reliability.high => (label: 'Fiabilité élevée', color: const Color(0xFF16A34A)),
      Reliability.medium => (label: 'Fiabilité moyenne', color: const Color(0xFFE8590C)),
      Reliability.low => (label: 'Fiabilité faible', color: const Color(0xFFDC2626)),
    };

// ------------------------------------------------------------ fiche technique

/// Fiche technique d'un jeu chez un bookmaker : informations vérifiées,
/// paramètres utilisés, formule et panneau de probabilités calculé par le moteur.
class GameSheetView extends StatelessWidget {
  final String gameKey, gameName, bookmaker;
  final CasinoGameSettings settings;

  const GameSheetView({
    super.key,
    required this.gameKey,
    required this.gameName,
    required this.bookmaker,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final sheet = sheetForGame(gameName);
    final s = settings;
    final needsRounds = s.engine == CasinoEngine.crash || s.engine == CasinoEngine.apple;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Section(
          title: '${sheet.name} • $bookmaker',
          icon: Icons.badge_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Line('Éditeur', sheet.publisher ?? 'Non vérifié', sub: sheet.publisherSource),
              _Line(
                'Mécanique',
                engineLabel(s.engine, s.oddsKind),
                sub: sheet.mechanicConfirmed ? null : 'Déduite du nom et du visuel : à confirmer dans le jeu',
              ),
              _Line(
                'RTP officiel de l\'éditeur',
                sheet.rtpVerified ? pct(sheet.rtp!, digits: 2) : 'Non vérifié',
                sub: sheet.rtpVerified ? '${sheet.source} (vérifié le ${sheet.checkedOn})' : null,
                warn: !sheet.rtpVerified,
              ),
              if (!sheet.rtpVerified && sheet.estimatedRtp != null)
                _Line(
                  status: ValueStatus.estimated,
                  'RTP relevé sur des sites tiers',
                  pct(sheet.estimatedRtp!, digits: 2),
                  sub: sheet.estimateSource,
                ),
              _Line(
                status: s.rtpStatus,
                'RTP utilisé par N23',
                s.engine == CasinoEngine.odds && s.oddsKind == OddsKind.colors
                    ? 'Calculé à partir de la roue'
                    : (s.engine == CasinoEngine.odds && s.oddsKind == OddsKind.custom ? 'Calculé pari par pari' : pct(s.rtp)),
                sub: rtpOriginLabel(s.rtpOrigin),
                warn: s.rtpOrigin == RtpOrigin.assumption,
              ),
              _Line('Avantage de la maison', pct(1 - s.rtp, digits: 2), sub: '1 − RTP utilisé'),
              _Line(
                status: s.maxStatus,
                'Multiplicateur maximal officiel',
                sheet.maxVerified ? mult(sheet.maxMultiplier!) : 'Non vérifié',
                sub: sheet.maxVerified ? sheet.source : null,
                warn: !sheet.maxVerified && s.engine == CasinoEngine.crash,
              ),
              if (!sheet.maxVerified && sheet.estimatedMax != null)
                _Line(
                  status: ValueStatus.estimated,
                  'Multiplicateur maximal (sites tiers)',
                  mult(sheet.estimatedMax!),
                  sub: sheet.estimateSource,
                ),
              if (sheet.note != null) ...[
                const SizedBox(height: 6),
                Text(sheet.note!, style: const TextStyle(color: Color(0xFFE8590C), fontSize: 12.5, height: 1.35)),
              ],
            ],
          ),
        ),
        Section(
          title: 'Statut des paramètres',
          icon: Icons.fact_check_outlined,
          order: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Line('RTP', pct(s.rtp, digits: 2), status: s.rtpStatus, sub: rtpOriginLabel(s.rtpOrigin)),
              _Line(
                'Multiplicateur maximal',
                s.maxMultiplier == null ? 'Inconnu (simulations plafonnées à ×1 000 000)' : mult(s.maxMultiplier!),
                status: s.maxStatus,
              ),
              _Line('Règles du jeu', engineLabel(s.engine, s.oddsKind), status: s.rulesStatus, sub: s.rulesNote),
              _Line(
                'Probabilités et multiplicateurs',
                'Formule du moteur',
                status: derivedStatus([s.rtpStatus, s.rulesStatus]),
                sub: 'Calculés par la formule ; leur statut est le plus faible de ceux du RTP et des règles.',
              ),
              const SizedBox(height: 6),
              const Text(
                'Une HYPOTHÈSE fait fonctionner le moteur ; elle n\'est jamais une donnée officielle. Remplacez-la '
                'dans « Réglages » par la valeur affichée dans le jeu.',
                style: TextStyle(color: AppColors.textGrey, fontSize: 12),
              ),
            ],
          ),
        ),
        Section(
          title: 'Validation des paramètres',
          icon: Icons.rule_folder_outlined,
          order: 1,
          child: IssueList(validateSettings(s, sheet)),
        ),
        Section(
          title: 'Fiabilité des informations',
          icon: Icons.verified_outlined,
          order: 1,
          child: needsRounds
              ? FutureBuilder<int>(
                  future: casinoData.roundCount(gameKey),
                  builder: (context, snap) => _ReliabilityView(reliabilityOf(sheet, s, rounds: snap.data)),
                )
              : _ReliabilityView(reliabilityOf(sheet, s)),
        ),
        Section(
          title: 'Règles et formule',
          icon: Icons.rule_rounded,
          order: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(sheet.rules, style: const TextStyle(height: 1.4)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFF3F0FF), borderRadius: BorderRadius.circular(10)),
                child: Text(sheet.formula, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
              ),
            ],
          ),
        ),
        Section(
          title: 'Probabilités théoriques',
          icon: Icons.percent_rounded,
          order: 3,
          child: _ProbabilityPanel(settings: s),
        ),
        if (sheet.unverified.isNotEmpty)
          Section(
            title: 'Informations non vérifiées',
            icon: Icons.help_outline_rounded,
            order: 4,
            child: Text(
              '${sheet.unverified.join(' • ')}.\nÀ relever dans la fiche « Règles » du jeu chez $bookmaker, puis à saisir '
              'dans « Réglages ».',
              style: const TextStyle(height: 1.4),
            ),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  final String label, value;
  final String? sub;
  final bool warn;
  final ValueStatus? status;

  const _Line(this.label, this.value, {this.sub, this.warn = false, this.status});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(label, style: const TextStyle(color: AppColors.textGrey, fontSize: 13)),
                Text(
                  value,
                  style: TextStyle(fontWeight: FontWeight.w800, color: warn ? const Color(0xFFE8590C) : AppColors.textDark),
                ),
                if (status != null) ValueStatusBadge(status!),
              ],
            ),
            if (sub != null && sub!.isNotEmpty) Text(sub!, style: const TextStyle(color: AppColors.textGrey, fontSize: 11.5)),
          ],
        ),
      );
}

class _ReliabilityView extends StatelessWidget {
  final ({Reliability level, List<String> reasons}) r;

  const _ReliabilityView(this.r);

  @override
  Widget build(BuildContext context) {
    final st = reliabilityStyle(r.level);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: st.color.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
          child: Text(st.label, style: TextStyle(color: st.color, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 6),
        for (final reason in r.reasons) Text('• $reason', style: const TextStyle(fontSize: 13, height: 1.4)),
        const SizedBox(height: 6),
        const Text(
          'Cet indicateur mesure la qualité des paramètres et des données, pas une capacité à prévoir les parties.',
          style: TextStyle(color: AppColors.textGrey, fontSize: 12),
        ),
      ],
    );
  }
}

/// Tableau calculé par le moteur du jeu (jamais de valeurs saisies à la main).
class _ProbabilityPanel extends StatelessWidget {
  final CasinoGameSettings settings;

  const _ProbabilityPanel({required this.settings});

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final (header, rows) = switch (s.engine) {
      CasinoEngine.crash => (
          const ['Retrait à', 'P(atteint)', 'P(perte)', 'Espérance', 'Écart-type'],
          [
            for (final x in const [1.2, 1.5, 2.0, 3.0, 5.0, 10.0, 20.0, 50.0])
              if (s.maxMultiplier == null || x <= s.maxMultiplier!)
                () {
                  final p = s.crashConfig.survival(x);
                  return [mult(x), pct(p, digits: 2), pct(1 - p, digits: 2), pct(p * x - 1), num2(x * math.sqrt(p * (1 - p)))];
                }(),
          ],
        ),
      CasinoEngine.mines => (
          const ['Cases', 'P(survie)', 'Risque à ce clic', 'Multiplicateur', 'Espérance'],
          [
            for (final st in minesTable(s.minesConfig).take(10))
              [
                '${st.picks}',
                pct(st.survival, digits: 2),
                // Probabilité conditionnelle de tomber sur une mine au k-ième clic.
                pct(s.mines / (s.cells - st.picks + 1), digits: 2),
                mult(st.multiplier),
                pct(st.expectedValue),
              ],
          ],
        ),
      CasinoEngine.odds => (
          const ['Pari', 'Probabilité', 'Multiplicateur', 'Espérance', 'Écart-type'],
          [
            for (final b in oddsBets(s.oddsConfig))
              [b.label, pct(b.probability, digits: 2), mult(b.multiplier), pct(b.expectedValue), num2(b.sd)],
          ],
        ),
      CasinoEngine.apple => (
          const ['Rangée', 'Risque', 'P(y arriver)', 'Multiplicateur', 'Espérance'],
          [
            for (final t in analyzeApple(s.rows, const []).theory)
              [
                '${t.row}',
                pct(t.rules.risk),
                pct(t.cumulativeSurvival, digits: 2),
                t.rules.multiplier > 0 ? mult(t.rules.multiplier) : '—',
                t.expectedValue.isNaN ? '—' : pct(t.expectedValue),
              ],
          ],
        ),
      CasinoEngine.none => (const <String>[], const <List<String>>[]),
    };
    if (rows.isEmpty) {
      return const Text('Règles non renseignées : aucune probabilité ne peut être calculée.',
          style: TextStyle(color: AppColors.textGrey));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 36,
        dataRowMinHeight: 30,
        dataRowMaxHeight: 36,
        columnSpacing: 18,
        columns: [for (final h in header) DataColumn(label: Text(h, style: const TextStyle(fontSize: 12.5)))],
        rows: [
          for (final r in rows) DataRow(cells: [for (final c in r) DataCell(Text(c, style: const TextStyle(fontSize: 12.5)))]),
        ],
      ),
    );
  }
}


/// Liste des problèmes de validation, avec leur niveau.
class IssueList extends StatelessWidget {
  final List<SettingIssue> issues;

  const IssueList(this.issues, {super.key});

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) {
      return const Text('Paramètres cohérents : aucune anomalie détectée.', style: TextStyle(color: Color(0xFF16A34A)));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in issues)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  switch (i.level) {
                    IssueLevel.error => Icons.error_rounded,
                    IssueLevel.warning => Icons.warning_amber_rounded,
                    IssueLevel.info => Icons.info_outline_rounded,
                  },
                  size: 18,
                  color: switch (i.level) {
                    IssueLevel.error => const Color(0xFFDC2626),
                    IssueLevel.warning => const Color(0xFFE8590C),
                    IssueLevel.info => AppColors.textGrey,
                  },
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(i.message, style: const TextStyle(fontSize: 13, height: 1.35))),
              ],
            ),
          ),
      ],
    );
  }
}
