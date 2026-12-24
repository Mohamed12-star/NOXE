/// Laboratoire de simulation : tirages SIMULÉS selon la loi théorique du jeu.
///
/// Ces résultats ne sont jamais mélangés aux parties réellement observées :
/// ils servent à vérifier les formules (théorie ≈ simulation) et à montrer la
/// dispersion réelle des résultats autour de l'espérance.
///
/// La mémoire utilisée ne dépend pas du nombre de simulations (comptages et
/// histogramme à classes logarithmiques), ce qui permet 1 000 000 de tirages
/// et plus sur téléphone.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'apple_engine.dart';
import 'mines_engine.dart';
import 'stats.dart';

// ------------------------------------------------------------ Crash

/// Tire un multiplicateur selon P(M ≥ x) = r / x, tronqué au centime comme
/// les jeux, et plafonné à [cap]. Pour x multiple de 0,01 :
/// P(⌊100·r/U⌋/100 ≥ x) = P(U ≤ r/x) = r/x, avec U uniforme sur ]0, 1].
double sampleCrash(math.Random rnd, double rtp, {double cap = 1e6}) {
  final u = 1 - rnd.nextDouble();
  final m = (100 * rtp / u).floorToDouble() / 100;
  if (m < 1) return 1;
  return m > cap ? cap : m;
}

class LabTarget {
  final double target;
  final int hits;
  final double freq, theory;
  final ({double low, double high}) ci;

  /// Écart standardisé simulation − théorie.
  final double z;

  const LabTarget(this.target, this.hits, this.freq, this.theory, this.ci, this.z);

  bool get theoryInsideCi => theory >= ci.low && theory <= ci.high;
}

class LabBucket {
  final double from, to;
  final int count;
  final double theory;

  const LabBucket(this.from, this.to, this.count, this.theory);
}

class CrashLabParams {
  final double rtp, cap, strategyTarget;
  final List<double> targets;
  final int n, seed;

  const CrashLabParams({
    required this.rtp,
    required this.targets,
    required this.n,
    this.strategyTarget = 2,
    this.cap = 1e6,
    this.seed = 23,
  });
}

class CrashLabResult {
  final CrashLabParams params;
  final List<LabTarget> targets;
  final List<LabBucket> buckets;
  final ({double stat, int df, double p}) fit;

  /// Quantiles simulés (estimés sur l'histogramme fin) et théoriques.
  final List<({double q, double simulated, double theory})> quantiles;

  /// Gain pour 1 misé en encaissant à [CrashLabParams.strategyTarget].
  final double meanReturn, sdReturn, theoryMeanReturn, theorySdReturn;
  final ({double low, double high}) meanReturnCi;
  final int elapsedMs;

  const CrashLabResult({
    required this.params,
    required this.targets,
    required this.buckets,
    required this.fit,
    required this.quantiles,
    required this.meanReturn,
    required this.sdReturn,
    required this.theoryMeanReturn,
    required this.theorySdReturn,
    required this.meanReturnCi,
    required this.elapsedMs,
  });

  double get simulatedRtp => meanReturn + 1;
  double get theoryRtp => theoryMeanReturn + 1;
}

const labBucketEdges = [1.0, 1.2, 1.5, 2.0, 3.0, 5.0, 10.0, 100.0];

/// P(M ≥ x) de la loi simulée (plafond compris).
double crashSurvival(double x, double rtp, double cap) => x <= 1 ? 1 : (x > cap ? 0 : math.min(1, rtp / x));

/// Lance la simulation (fonction de haut niveau : utilisable avec `compute`).
CrashLabResult runCrashLab(CrashLabParams p) {
  final watch = Stopwatch()..start();
  final rnd = seeded(p.seed);
  final hits = List<int>.filled(p.targets.length, 0);
  final bucketCounts = List<int>.filled(labBucketEdges.length, 0);
  // Histogramme fin en ln M pour les quantiles : 4 000 classes jusqu'au plafond.
  const fine = 4000;
  final lnCap = math.log(p.cap);
  final hist = Int64List(fine + 1);
  final x = p.strategyTarget;
  var sumR = 0.0, sumR2 = 0.0;

  for (var i = 0; i < p.n; i++) {
    final m = sampleCrash(rnd, p.rtp, cap: p.cap);
    for (var t = 0; t < p.targets.length; t++) {
      if (m >= p.targets[t]) hits[t]++;
    }
    var b = labBucketEdges.length - 1;
    while (b > 0 && m < labBucketEdges[b]) {
      b--;
    }
    bucketCounts[b]++;
    hist[(math.log(m) / lnCap * fine).floor().clamp(0, fine)]++;
    final r = m >= x ? x - 1 : -1.0;
    sumR += r;
    sumR2 += r * r;
  }

  final targets = <LabTarget>[];
  for (var t = 0; t < p.targets.length; t++) {
    final th = crashSurvival(p.targets[t], p.rtp, p.cap);
    final f = hits[t] / p.n;
    final se = math.sqrt(th * (1 - th) / p.n);
    targets.add(LabTarget(p.targets[t], hits[t], f, th, wilson(hits[t], p.n), se == 0 ? 0 : (f - th) / se));
  }

  final buckets = <LabBucket>[];
  for (var b = 0; b < labBucketEdges.length; b++) {
    final from = labBucketEdges[b];
    final to = b + 1 < labBucketEdges.length ? labBucketEdges[b + 1] : double.infinity;
    final th = crashSurvival(from, p.rtp, p.cap) - (to.isInfinite ? 0 : crashSurvival(to, p.rtp, p.cap));
    buckets.add(LabBucket(from, to, bucketCounts[b], th));
  }
  final fit = chiSquareGof(bucketCounts, [for (final b in buckets) b.theory]);

  final quantiles = <({double q, double simulated, double theory})>[];
  for (final q in const [0.5, 0.9, 0.99]) {
    var acc = 0, idx = 0;
    final need = (q * p.n).ceil();
    while (idx <= fine && acc + hist[idx] < need) {
      acc += hist[idx];
      idx++;
    }
    final sim = math.exp((idx + 0.5) / fine * lnCap); // centre de la classe : erreur relative ≤ ln(cap)/8000
    // Quantile théorique : P(M < y) = 1 − r/y ⇒ y = r / (1 − q), au moins 1.
    final th = math.min(p.cap, math.max(1.0, p.rtp / (1 - q)));
    quantiles.add((q: q, simulated: sim, theory: th));
  }

  final meanR = sumR / p.n;
  final varR = math.max(0.0, sumR2 / p.n - meanR * meanR) * p.n / math.max(1, p.n - 1);
  final sdR = math.sqrt(varR);
  final px = crashSurvival(x, p.rtp, p.cap);
  final h = z95 * sdR / math.sqrt(p.n);
  watch.stop();
  return CrashLabResult(
    params: p,
    targets: targets,
    buckets: buckets,
    fit: fit,
    quantiles: quantiles,
    meanReturn: meanR,
    sdReturn: sdR,
    // Gain R = x·1{M ≥ x} − 1 : E = p·x − 1 ; Var = x²·p·(1 − p).
    theoryMeanReturn: px * x - 1,
    theorySdReturn: x * math.sqrt(px * (1 - px)),
    meanReturnCi: (low: meanR - h, high: meanR + h),
    elapsedMs: watch.elapsedMilliseconds,
  );
}

// ------------------------------------------------------------ jeux à étapes (Apple of Fortune, Mines)

/// Résultat générique d'un jeu « on avance d'étape en étape puis on encaisse ».
class StepLabResult {
  final int n, stopAt;

  /// Fréquence simulée d'atteindre chaque étape 1..stopAt, et sa théorie.
  final List<({int step, int reached, double freq, double theory, ({double low, double high}) ci})> steps;
  final double multiplier;
  final double meanReturn, sdReturn, theoryMeanReturn, theorySdReturn;
  final ({double low, double high}) meanReturnCi;
  final int elapsedMs;

  const StepLabResult({
    required this.n,
    required this.stopAt,
    required this.steps,
    required this.multiplier,
    required this.meanReturn,
    required this.sdReturn,
    required this.theoryMeanReturn,
    required this.theorySdReturn,
    required this.meanReturnCi,
    required this.elapsedMs,
  });

  double get simulatedRtp => meanReturn + 1;
  double get theoryRtp => theoryMeanReturn + 1;
}

StepLabResult _runSteps({
  required int n,
  required int seed,
  required int stopAt,
  required double multiplier,
  required double Function(int step) stepSurvival, // P(passer l'étape | étapes précédentes passées)
}) {
  final watch = Stopwatch()..start();
  final rnd = seeded(seed);
  final reached = List<int>.filled(stopAt + 1, 0);
  final probs = [for (var s = 1; s <= stopAt; s++) stepSurvival(s)];
  var sumR = 0.0, sumR2 = 0.0;
  for (var i = 0; i < n; i++) {
    var s = 0;
    while (s < stopAt && rnd.nextDouble() < probs[s]) {
      s++;
      reached[s]++;
    }
    final r = s == stopAt ? multiplier - 1 : -1.0;
    sumR += r;
    sumR2 += r * r;
  }
  var cum = 1.0;
  final steps = <({int step, int reached, double freq, double theory, ({double low, double high}) ci})>[];
  for (var s = 1; s <= stopAt; s++) {
    cum *= probs[s - 1];
    steps.add((step: s, reached: reached[s], freq: reached[s] / n, theory: cum, ci: wilson(reached[s], n)));
  }
  final meanR = sumR / n;
  final sdR = math.sqrt(math.max(0.0, sumR2 / n - meanR * meanR) * n / math.max(1, n - 1));
  final h = z95 * sdR / math.sqrt(n);
  watch.stop();
  return StepLabResult(
    n: n,
    stopAt: stopAt,
    steps: steps,
    multiplier: multiplier,
    meanReturn: meanR,
    sdReturn: sdR,
    theoryMeanReturn: cum * multiplier - 1,
    theorySdReturn: multiplier * math.sqrt(cum * (1 - cum)),
    meanReturnCi: (low: meanR - h, high: meanR + h),
    elapsedMs: watch.elapsedMilliseconds,
  );
}

class AppleLabParams {
  final List<AppleRow> rows;
  final int stopAt, n, seed;

  const AppleLabParams({required this.rows, required this.stopAt, required this.n, this.seed = 23});
}

/// Apple of Fortune : on encaisse après la rangée [AppleLabParams.stopAt].
StepLabResult runAppleLab(AppleLabParams p) => _runSteps(
  n: p.n,
  seed: p.seed,
  stopAt: p.stopAt,
  multiplier: p.rows[p.stopAt - 1].multiplier,
  stepSurvival: (s) => p.rows[s - 1].survival,
);

class MinesLabParams {
  final MinesConfig config;
  final int picks, n, seed;

  const MinesLabParams({required this.config, required this.picks, required this.n, this.seed = 23});
}

/// Mines : on encaisse après [MinesLabParams.picks] cases sûres.
/// À l'étape i (1-indexée) il reste N − i + 1 cases dont m mines.
StepLabResult runMinesLab(MinesLabParams p) => _runSteps(
  n: p.n,
  seed: p.seed,
  stopAt: p.picks,
  multiplier: p.config.multiplier(p.picks),
  stepSurvival: (s) => (p.config.cells - p.config.mines - (s - 1)) / (p.config.cells - (s - 1)),
);

class OddsLabParams {
  final double probability, multiplier;
  final int n, seed;

  const OddsLabParams({required this.probability, required this.multiplier, required this.n, this.seed = 23});
}

/// Jeux à tirage unique : un pari de probabilité p payant m.
StepLabResult runOddsLab(OddsLabParams p) => _runSteps(
      n: p.n,
      seed: p.seed,
      stopAt: 1,
      multiplier: p.multiplier,
      stepSurvival: (_) => p.probability,
    );
