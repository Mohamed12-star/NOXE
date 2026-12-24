/// Qualité des données et détection d'anomalies.
///
/// Chaque anomalie porte un indicateur (comptage ou statistique de test, avec
/// sa p-valeur) et une explication. Les tests statistiques sont corrigés pour
/// la multiplicité (Bonferroni : seuil 0,05 / nombre de tests), pour ne pas
/// « trouver » des anomalies par hasard en multipliant les essais.
///
/// Une anomalie statistique signale un problème de collecte ou un écart avec
/// la loi annoncée. Elle ne rend PAS la prochaine partie prévisible.
library;

import 'dart:math' as math;

import 'apple_engine.dart';
import 'stats.dart';

enum AnomalyLevel { info, warning, alert }

class Anomaly {
  final String code, title, indicator, explanation;
  final double? pValue;
  final AnomalyLevel level;

  const Anomaly({
    required this.code,
    required this.title,
    required this.indicator,
    required this.explanation,
    required this.level,
    this.pValue,
  });
}

class DataQualityReport {
  final int records, usable, statTests;
  final double alpha;
  final List<Anomaly> anomalies;

  const DataQualityReport(this.records, this.usable, this.statTests, this.alpha, this.anomalies);

  bool get clean => anomalies.every((a) => a.level == AnomalyLevel.info);

  /// Part des enregistrements exploitables (0..1).
  double get completeness => records == 0 ? 0 : usable / records;
}

const _noPrediction = 'Cela ne rend pas la prochaine partie prévisible.';

/// Contrôle des multiplicateurs Crash enregistrés (ordre chronologique).
/// [values] contient null pour un enregistrement sans multiplicateur.
DataQualityReport crashDataQuality(
  List<double?> values, {
  required double rtp,
  double mainTarget = 2,
  double? maxMultiplier,
  int window = 100,
}) {
  final out = <Anomaly>[];
  final records = values.length;
  final missing = values.where((v) => v == null).length;
  final invalid = values.where((v) => v != null && (!v.isFinite || v < 1)).length;
  final xs = [
    for (final v in values)
      if (v != null && v.isFinite && v >= 1) v,
  ];
  final n = xs.length;

  if (records == 0) {
    return const DataQualityReport(0, 0, 0, 0.05, [
      Anomaly(
        code: 'empty',
        title: 'Aucune donnée',
        indicator: '0 partie',
        explanation: 'Aucune partie n\'est enregistrée : seule la loi théorique du jeu peut être affichée.',
        level: AnomalyLevel.info,
      ),
    ]);
  }
  if (missing > 0) {
    out.add(
      Anomaly(
        code: 'missing',
        title: 'Données manquantes',
        indicator: '$missing enregistrement(s) sans multiplicateur',
        explanation: 'Ces lignes sont ignorées par les calculs. Vérifiez la saisie ou l\'import.',
        level: AnomalyLevel.warning,
      ),
    );
  }
  if (invalid > 0) {
    out.add(
      Anomaly(
        code: 'invalid',
        title: 'Valeurs incohérentes',
        indicator: '$invalid valeur(s) < 1 ou non numériques',
        explanation:
            'Un multiplicateur Crash vaut au moins 1,00. Ces valeurs sont des erreurs de saisie et sont ignorées.',
        level: AnomalyLevel.alert,
      ),
    );
  }
  final notCents = xs.where((v) => ((v * 100) - (v * 100).roundToDouble()).abs() > 1e-6).length;
  if (notCents > 0) {
    out.add(
      Anomaly(
        code: 'precision',
        title: 'Précision inhabituelle',
        indicator: '$notCents valeur(s) avec plus de 2 décimales',
        explanation:
            'Les jeux affichent les multiplicateurs au centime. Plus de décimales indique souvent '
            'une conversion ou une source de données différente.',
        level: AnomalyLevel.warning,
      ),
    );
  }
  if (maxMultiplier != null && maxMultiplier > 1) {
    final above = xs.where((v) => v > maxMultiplier).length;
    if (above > 0) {
      out.add(
        Anomaly(
          code: 'above_max',
          title: 'Au-delà du maximum du jeu',
          indicator: '$above valeur(s) > ${maxMultiplier.toStringAsFixed(0)}',
          explanation: 'Le jeu ne peut pas dépasser son multiplicateur maximal : erreur de saisie probable.',
          level: AnomalyLevel.alert,
        ),
      );
    }
  }

  // Séquences répétées : un même bloc de 8 valeurs consécutives présent deux
  // fois est quasi impossible par hasard → double import probable.
  const block = 8;
  if (n >= 2 * block) {
    final seen = <String, int>{};
    var repeats = 0;
    int? firstAt;
    for (var i = 0; i + block <= n; i++) {
      final key = xs.sublist(i, i + block).map((v) => v.toStringAsFixed(2)).join('|');
      final prev = seen[key];
      if (prev != null && i - prev >= block) {
        repeats++;
        firstAt ??= i;
        i += block - 1; // ne compte pas plusieurs fois le même bloc
      } else {
        seen.putIfAbsent(key, () => i);
      }
    }
    if (repeats > 0) {
      out.add(
        Anomaly(
          code: 'duplicates',
          title: 'Séquences répétées',
          indicator: '$repeats bloc(s) de $block parties identiques (dès la partie n° ${firstAt! + 1})',
          explanation:
              'Les mêmes parties semblent avoir été importées deux fois. Supprimez le doublon avant '
              'd\'analyser : il fausse toutes les fréquences.',
          level: AnomalyLevel.alert,
        ),
      );
    }
  }

  if (n < 100) {
    out.add(
      Anomaly(
        code: 'small',
        title: 'Échantillon trop petit',
        indicator: '$n partie(s) exploitables',
        explanation: 'Au moins 100 parties sont nécessaires pour des tests fiables, idéalement plus de 1 000.',
        level: AnomalyLevel.info,
      ),
    );
  }

  // ---- tests statistiques (corrigés de Bonferroni)
  final tests = <({String code, String title, String indicator, String explanation, double p})>[];

  if (n >= 30) {
    // Crash immédiat : P(M < 1,01) = 1 − r / 1,01.
    final k = xs.where((v) => v < 1.01).length;
    final p0 = 1 - rtp / 1.01;
    final p = binomialTest(k, n, p0);
    tests.add((
      code: 'instant',
      title: 'Fréquence des crashs immédiats (×1,00)',
      indicator: 'Observé ${(k / n * 100).toStringAsFixed(1)} % contre ${(p0 * 100).toStringAsFixed(1)} % attendu',
      explanation:
          'Un écart peut venir d\'une collecte sélective (parties notables notées plus souvent) '
          'ou d\'un RTP réel différent de celui saisi.',
      p: p,
    ));

    // Distribution par classes (χ²).
    const edges = [1.0, 1.2, 1.5, 2.0, 3.0, 5.0, 10.0];
    final obs = <int>[], probs = <double>[];
    double surv(double x) => x <= 1 ? 1 : math.min(1, rtp / x);
    for (var i = 0; i < edges.length; i++) {
      final a = edges[i];
      final b = i + 1 < edges.length ? edges[i + 1] : double.infinity;
      obs.add(xs.where((m) => m >= a && m < b).length);
      probs.add(surv(a) - (b.isInfinite ? 0 : surv(b)));
    }
    final fit = chiSquareGof(obs, probs);
    tests.add((
      code: 'distribution',
      title: 'Distribution des multiplicateurs',
      indicator: 'χ² = ${fit.stat.toStringAsFixed(2)} (ddl ${fit.df})',
      explanation: 'Compare la répartition observée par classes (1–1,2 ; 1,2–1,5 ; … ; ≥ 10) à la loi du jeu.',
      p: fit.p,
    ));
  }

  if (n >= 3 * window) {
    // Écart persistant : fenêtres consécutives de [window] parties. Si le jeu
    // suit sa loi, chaque fenêtre est au-dessus ou au-dessous de l'attendu
    // avec probabilité ≈ 1/2 (test des signes).
    final p0 = math.min(1.0, rtp / mainTarget);
    final w = n ~/ window;
    var above = 0, ties = 0;
    var maxZ = 0.0;
    for (var k = 0; k < w; k++) {
      final hits = xs.sublist(k * window, (k + 1) * window).where((m) => m >= mainTarget).length;
      final exp = p0 * window;
      if (hits > exp) {
        above++;
      } else if (hits == exp) {
        ties++;
      }
      final z = (hits - exp) / math.sqrt(window * p0 * (1 - p0));
      if (z.abs() > maxZ.abs()) maxZ = z;
    }
    final m = w - ties;
    final p = m == 0 ? 1.0 : binomialTest(above, m, 0.5);
    tests.add((
      code: 'persistent',
      title: 'Écart persistant à ×${mainTarget.toStringAsFixed(mainTarget == mainTarget.roundToDouble() ? 0 : 2)}',
      indicator: '$above fenêtre(s) sur $m au-dessus de l\'attendu, |z| max = ${maxZ.abs().toStringAsFixed(2)}',
      explanation:
          'Fenêtres successives de $window parties. Un déséquilibre durable signale un RTP réel '
          'différent, un changement de collecte ou de version du jeu.',
      p: p,
    ));
  }

  final alpha = tests.isEmpty ? 0.05 : 0.05 / tests.length;
  for (final t in tests) {
    final flagged = t.p < alpha;
    out.add(
      Anomaly(
        code: t.code,
        title: t.title,
        indicator: t.indicator,
        explanation: flagged ? '${t.explanation} $_noPrediction' : 'Aucun écart significatif. ${t.explanation}',
        level: flagged ? AnomalyLevel.alert : AnomalyLevel.info,
        pValue: t.p,
      ),
    );
  }
  return DataQualityReport(records, n, tests.length, alpha, out);
}

/// Contrôle des observations Apple of Fortune (rangée + cases perdantes).
DataQualityReport appleDataQuality(List<({int? row, List<int> losing})> records, List<AppleRow> rules) {
  final out = <Anomaly>[];
  var bad = 0, wrongCount = 0, missing = 0;
  for (final r in records) {
    if (r.row == null || r.losing.isEmpty) {
      missing++;
      continue;
    }
    if (r.row! < 1 || r.row! > rules.length) {
      bad++;
      continue;
    }
    final rule = rules[r.row! - 1];
    if (r.losing.any((c) => c < 1 || c > rule.cells) || r.losing.toSet().length != r.losing.length) {
      bad++;
    } else if (r.losing.length != rule.losing) {
      wrongCount++;
    }
  }
  if (records.isEmpty) {
    out.add(
      const Anomaly(
        code: 'empty',
        title: 'Aucune observation',
        indicator: '0 observation',
        explanation: 'Seule la loi théorique, calculée à partir des règles saisies, peut être affichée.',
        level: AnomalyLevel.info,
      ),
    );
  }
  if (missing > 0) {
    out.add(
      Anomaly(
        code: 'missing',
        title: 'Données manquantes',
        indicator: '$missing enregistrement(s) incomplet(s)',
        explanation: 'Rangée ou cases perdantes absentes : ces lignes sont ignorées.',
        level: AnomalyLevel.warning,
      ),
    );
  }
  if (bad > 0) {
    out.add(
      Anomaly(
        code: 'invalid',
        title: 'Observations incohérentes',
        indicator: '$bad observation(s) hors de la grille',
        explanation: 'Rangée inexistante, case hors limites ou case répétée : erreur de saisie.',
        level: AnomalyLevel.alert,
      ),
    );
  }
  if (wrongCount > 0) {
    out.add(
      Anomaly(
        code: 'rules',
        title: 'Nombre de cases perdantes différent des règles',
        indicator: '$wrongCount observation(s)',
        explanation: 'Soit la saisie est incomplète, soit les règles enregistrées ne correspondent pas au jeu.',
        level: AnomalyLevel.alert,
      ),
    );
  }
  final usable = records.length - missing - bad;
  return DataQualityReport(records.length, usable, 0, 0.05, out);
}
