/// Moteur statistique des jeux « Crash » (Aviator, JetX, Spaceman, Lucky Jet…).
///
/// RÈGLES DU JEU ET MODÈLE THÉORIQUE
/// Chaque partie tire un multiplicateur M ≥ 1 avec un générateur aléatoire
/// « provably fair », indépendant des parties précédentes. Pour un jeu de taux
/// de redistribution (RTP) r, la loi documentée est :
///     P(M ≥ x) = r / x   pour x > 1      (et P(M = 1,00) = 1 − r).
/// Miser 1 en encaissant à x rapporte x avec probabilité r/x, d'où une
/// espérance E = (r/x)·x − 1 = r − 1 : négative et identique pour TOUTES les
/// cibles (≈ −3 % par mise pour r = 97 %). Aucune cible n'est « meilleure ».
///
/// CE QUE FAIT LE MOTEUR
/// 1. Fréquences observées P̂(M ≥ x), IC de Wilson, test binomial vs r/x.
/// 2. Distribution observée vs théorique (χ² d'adéquation par classes).
/// 3. Tests d'indépendance : runs, autocorrélation de ln M, chaîne de Markov.
/// 4. Régression logistique sur les parties précédentes, validée
///    chronologiquement (70 % passé / 30 % futur), comparée à la référence
///    (fréquence de base) : Brier, Log Loss, calibration, surapprentissage.
/// 5. Monte-Carlo d'une stratégie (cible, nombre de parties, bankroll).
/// La probabilité affichée pour la prochaine partie est la loi du jeu ; le
/// modèle n'est utilisé que s'il bat la référence de façon significative.
library;

import 'dart:math' as math;

import 'stats.dart';

class CrashConfig {
  /// Taux de redistribution annoncé par l'éditeur (ex. 0,97).
  final double rtp;

  /// Multiplicateurs cibles étudiés.
  final List<double> targets;

  /// Cible principale pour les tests d'indépendance et le modèle.
  final double mainTarget;

  final bool logisticEnabled;
  final bool markovEnabled;
  final bool monteCarloEnabled;

  const CrashConfig({
    this.rtp = 0.97,
    this.targets = const [1.2, 1.5, 2, 3, 5, 10, 20, 50],
    this.mainTarget = 2,
    this.logisticEnabled = true,
    this.markovEnabled = true,
    this.monteCarloEnabled = true,
  });

  /// Probabilité théorique de dépasser x : min(1, r/x).
  double survival(double x) => x <= 1 ? 1 : math.min(1, rtp / x);
}

class TargetStat {
  final double target;
  final int hits, n;
  final double empirical, theoretical;
  final ({double low, double high}) ci;

  /// p-valeur du test binomial « fréquence observée = r/x ».
  final double pValue;

  const TargetStat(this.target, this.hits, this.n, this.empirical, this.theoretical, this.ci, this.pValue);

  /// Espérance théorique pour 1 misé : (r/x)·x − 1.
  double get expectedValue => theoretical * target - 1;

  /// Probabilité de perdre la mise.
  double get lossProbability => 1 - theoretical;

  bool get deviates => n >= 30 && pValue < 0.01;
}

class Bucket {
  final double from, to; // to = infini pour la dernière classe
  final int observed;
  final double theoretical; // probabilité théorique de la classe
  const Bucket(this.from, this.to, this.observed, this.theoretical);
}

class ModelEvaluation {
  final int trainSize, testSize;
  final double modelBrier, baselineBrier, theoryBrier;
  final double modelLogLoss, baselineLogLoss;
  final double trainBrier;

  /// Score de compétence : 1 − Brier(modèle) / Brier(référence). > 0 = mieux.
  final double skill;

  /// p-valeur du test apparié (différences d'erreurs quadratiques, z).
  final double pValue;
  final List<({double predicted, double observed, int count})> calibration;

  const ModelEvaluation({
    required this.trainSize,
    required this.testSize,
    required this.modelBrier,
    required this.baselineBrier,
    required this.theoryBrier,
    required this.modelLogLoss,
    required this.baselineLogLoss,
    required this.trainBrier,
    required this.skill,
    required this.pValue,
    required this.calibration,
  });

  bool get beatsBaseline => skill > 0 && pValue < 0.05;

  /// Surapprentissage : bien meilleur sur le passé que sur le futur.
  bool get overfits => testSize > 0 && trainBrier < modelBrier - 0.01;
}

/// Validation croisée chronologique (« rolling origin ») : pour chaque pli k,
/// le modèle apprend sur les blocs 0..k−1 et prédit le bloc k, jamais
/// l'inverse. Aucune donnée future n'entre dans l'apprentissage.
class CrossValidation {
  final List<double> foldSkills;

  const CrossValidation(this.foldSkills);

  int get folds => foldSkills.length;
  int get positiveFolds => foldSkills.where((s) => s > 0).length;
  double get meanSkill => mean(foldSkills);
  double get sdSkill => folds > 1 ? stdDev(foldSkills) : 0;

  /// Le modèle fait mieux que la référence sur (presque) tous les plis.
  bool get consistent => folds > 0 && meanSkill > 0 && positiveFolds >= folds - 1;
}

class MonteCarloResult {
  final double target;
  final int rounds, paths;
  final double stake, bankroll;
  final double meanProfit, sdProfit, p5, p95;
  final double probProfit, probRuin;

  /// Espérance exacte : rounds·stake·(r − 1).
  final double exactMean;

  const MonteCarloResult({
    required this.target,
    required this.rounds,
    required this.paths,
    required this.stake,
    required this.bankroll,
    required this.meanProfit,
    required this.sdProfit,
    required this.p5,
    required this.p95,
    required this.probProfit,
    required this.probRuin,
    required this.exactMean,
  });
}

class CrashAnalysis {
  final CrashConfig config;
  final int n;
  final double mean, median, max;
  final List<TargetStat> targets;
  final List<Bucket> buckets;
  final ({double stat, int df, double p})? fit;

  /// RTP implicite estimé au seuil principal : x·P̂(M ≥ x), avec IC.
  final double impliedRtp;
  final ({double low, double high}) impliedRtpCi;

  final ({int runs, double expected, double z, double p})? runs;
  final ({double r, double z, double p})? autocorr;
  final ({
    double pSuccessAfterSuccess,
    double pSuccessAfterFail,
    int nAfterSuccess,
    int nAfterFail,
    double chi2,
    double p,
  })?
  markov;
  final int longestLosingStreak;
  final double expectedLongestLosingStreak;

  final ModelEvaluation? model;
  final String? modelSkippedReason;

  /// Validation croisée chronologique (null si moins de 300 parties).
  final CrossValidation? crossValidation;

  /// Changement de distribution : KS entre la 1re et la 2e moitié de ln M.
  final ({double d, double p})? drift;

  /// Probabilité retenue pour la prochaine partie au seuil principal.
  final double nextProbability;
  final String algorithm;

  const CrashAnalysis({
    required this.config,
    required this.n,
    required this.mean,
    required this.median,
    required this.max,
    required this.targets,
    required this.buckets,
    required this.fit,
    required this.impliedRtp,
    required this.impliedRtpCi,
    required this.runs,
    required this.autocorr,
    required this.markov,
    required this.longestLosingStreak,
    required this.expectedLongestLosingStreak,
    required this.model,
    required this.modelSkippedReason,
    this.crossValidation,
    this.drift,
    required this.nextProbability,
    required this.algorithm,
  });

  /// Aucun test ne détecte de dépendance entre parties.
  bool get looksIndependent =>
      (runs == null || runs!.p >= 0.05) &&
      (autocorr == null || autocorr!.p >= 0.05) &&
      (markov == null || markov!.p >= 0.05);

  bool get matchesTheory => fit == null || fit!.p >= 0.01;

  /// Avantage prédictif DÉMONTRÉ : le modèle bat la référence sur les données
  /// futures (test apparié), sans surapprentissage, et de façon stable en
  /// validation croisée. Sinon, seule la loi du jeu est utilisée.
  bool get predictiveEdge =>
      model != null &&
      model!.beatsBaseline &&
      !model!.overfits &&
      (crossValidation == null || crossValidation!.consistent);

  bool get distributionStable => drift == null || drift!.p >= 0.01;
}

/// Taille minimale pour entraîner et tester le modèle.
const minRoundsForModel = 100;

/// Limites des classes de l'histogramme.
const bucketEdges = [1.0, 1.2, 1.5, 2.0, 3.0, 5.0, 10.0];

CrashAnalysis analyzeCrash(List<double> rounds, CrashConfig cfg) {
  final xs = [
    for (final r in rounds)
      if (r.isFinite && r >= 1) r,
  ];
  final n = xs.length;

  final targets = [
    for (final t in cfg.targets)
      () {
        final k = xs.where((m) => m >= t).length;
        final th = cfg.survival(t);
        return TargetStat(t, k, n, n == 0 ? double.nan : k / n, th, wilson(k, n), binomialTest(k, n, th));
      }(),
  ];

  final buckets = <Bucket>[];
  for (var i = 0; i < bucketEdges.length; i++) {
    final a = bucketEdges[i];
    final b = i + 1 < bucketEdges.length ? bucketEdges[i + 1] : double.infinity;
    final obs = xs.where((m) => m >= a && m < b).length;
    final th = cfg.survival(a) - (b.isInfinite ? 0 : cfg.survival(b));
    buckets.add(Bucket(a, b, obs, th));
  }
  final fit = n >= 30
      ? chiSquareGof([for (final b in buckets) b.observed], [for (final b in buckets) b.theoretical])
      : null;

  final main = cfg.mainTarget;
  final hits = [for (final m in xs) m >= main];
  final k = hits.where((h) => h).length;
  final ci = wilson(k, n);

  final runs = n >= 20 ? runsTest(hits) : null;
  final autocorr = n >= 20 ? autocorrelation([for (final m in xs) math.log(math.min(m, 1000))]) : null;
  final markov = cfg.markovEnabled && n >= 20 ? markov2(hits) : null;

  var longest = 0, cur = 0;
  for (final h in hits) {
    cur = h ? 0 : cur + 1;
    longest = math.max(longest, cur);
  }

  ModelEvaluation? model;
  String? skipped;
  if (!cfg.logisticEnabled) {
    skipped = 'Modèle désactivé par l\'administrateur.';
  } else if (n < minRoundsForModel) {
    skipped = 'Il faut au moins $minRoundsForModel parties pour entraîner puis tester le modèle ($n enregistrées).';
  } else {
    model = _evaluateLogistic(xs, main, cfg);
  }

  final cv = model != null && n >= 300 ? _crossValidate(xs, main) : null;
  final half = n ~/ 2;
  final drift = n >= 100
      ? ksTwoSample(
          [for (final m in xs.sublist(0, half)) math.log(math.min(m, 1e6))],
          [for (final m in xs.sublist(half)) math.log(math.min(m, 1e6))],
        )
      : null;
  final useModel = model != null && model.beatsBaseline && !model.overfits && (cv == null || cv.consistent);
  return CrashAnalysis(
    config: cfg,
    n: n,
    mean: n == 0 ? double.nan : xs.reduce((a, b) => a + b) / n,
    median: quantile(xs, 0.5),
    max: n == 0 ? double.nan : xs.reduce(math.max),
    targets: targets,
    buckets: buckets,
    fit: fit,
    impliedRtp: n == 0 ? double.nan : main * k / n,
    impliedRtpCi: (low: main * ci.low, high: main * ci.high),
    runs: runs,
    autocorr: autocorr,
    markov: markov,
    longestLosingStreak: longest,
    expectedLongestLosingStreak: expectedLongestRun(n, 1 - cfg.survival(main)),
    model: model,
    modelSkippedReason: skipped,
    crossValidation: cv,
    drift: drift,
    nextProbability: cfg.survival(main),
    algorithm: useModel
        ? 'Régression logistique (validée sur données futures)'
        : 'Loi théorique du jeu : P(M ≥ x) = RTP / x',
  );
}

/// Caractéristiques de la partie t (accès public pour les tests de fuite :
/// elles ne doivent dépendre QUE des parties 0..t−1).
List<double> crashFeatureRow(List<double> xs, int t, double target) => _features(xs, t, target);

/// 5 plis chronologiques sur 6 blocs consécutifs.
CrossValidation _crossValidate(List<double> xs, double target) {
  const lags = 10, folds = 5;
  final x = <List<double>>[], y = <bool>[];
  for (var t = lags; t < xs.length; t++) {
    x.add(_features(xs, t, target));
    y.add(xs[t] >= target);
  }
  final block = x.length ~/ (folds + 1);
  final skills = <double>[];
  for (var k = 1; k <= folds; k++) {
    final trainEnd = k * block, testEnd = k == folds ? x.length : (k + 1) * block;
    final yTrain = y.sublist(0, trainEnd);
    final m = LogisticModel.fit(x.sublist(0, trainEnd), yTrain);
    final yTest = y.sublist(trainEnd, testEnd);
    final p = [for (final r in x.sublist(trainEnd, testEnd)) m.predict(r)];
    final base = yTrain.where((v) => v).length / yTrain.length;
    final bb = brier(List.filled(yTest.length, base), yTest);
    skills.add(bb == 0 ? 0 : 1 - brier(p, yTest) / bb);
  }
  return CrossValidation(skills);
}

/// Caractéristiques d'une partie t : les 5 dernières issues au seuil, le
/// logarithme des 3 derniers multiplicateurs, la fréquence des 10 dernières.
List<double> _features(List<double> xs, int t, double target) => [
  for (var l = 1; l <= 5; l++) xs[t - l] >= target ? 1 : 0,
  for (var l = 1; l <= 3; l++) math.log(math.min(xs[t - l], 1000)),
  [for (var l = 1; l <= 10; l++) xs[t - l] >= target ? 1.0 : 0.0].reduce((a, b) => a + b) / 10,
];

ModelEvaluation _evaluateLogistic(List<double> xs, double target, CrashConfig cfg) {
  const lags = 10;
  final x = <List<double>>[], y = <bool>[];
  for (var t = lags; t < xs.length; t++) {
    x.add(_features(xs, t, target));
    y.add(xs[t] >= target);
  }
  // Séparation chronologique stricte : on apprend sur le passé, on teste sur la suite.
  final cut = (x.length * 0.7).floor();
  final xTrain = x.sublist(0, cut), yTrain = y.sublist(0, cut);
  final xTest = x.sublist(cut), yTest = y.sublist(cut);

  final m = LogisticModel.fit(xTrain, yTrain);
  final pTest = [for (final r in xTest) m.predict(r)];
  final pTrain = [for (final r in xTrain) m.predict(r)];
  final base = yTrain.where((v) => v).length / yTrain.length;
  final pBase = List.filled(yTest.length, base);
  final pTheory = List.filled(yTest.length, cfg.survival(target));

  // Test apparié : dᵢ = (base − y)² − (modèle − y)², z = d̄ / (s_d / √n).
  final d = [
    for (var i = 0; i < yTest.length; i++)
      math.pow(pBase[i] - (yTest[i] ? 1 : 0), 2) - math.pow(pTest[i] - (yTest[i] ? 1 : 0), 2),
  ].map((v) => v.toDouble()).toList();
  final sd = stdDev(d);
  final z = (sd.isNaN || sd == 0) ? 0.0 : mean(d) / (sd / math.sqrt(d.length));

  final mb = brier(pTest, yTest), bb = brier(pBase, yTest);
  return ModelEvaluation(
    trainSize: xTrain.length,
    testSize: xTest.length,
    modelBrier: mb,
    baselineBrier: bb,
    theoryBrier: brier(pTheory, yTest),
    modelLogLoss: logLoss(pTest, yTest),
    baselineLogLoss: logLoss(pBase, yTest),
    trainBrier: brier(pTrain, yTrain),
    skill: bb == 0 ? 0 : 1 - mb / bb,
    // Unilatéral : le modèle fait-il MIEUX que la référence ?
    pValue: 1 - normalCdf(z),
    calibration: calibration(pTest, yTest),
  );
}

/// Simulation Monte-Carlo d'une stratégie : miser `stake` à chaque partie et
/// encaisser à `target`, pendant `rounds` parties, avec une bankroll de départ.
/// Chaque partie : gain (target − 1)·stake avec probabilité r/target, sinon
/// perte de la mise. Ruine = bankroll insuffisante pour miser.
MonteCarloResult simulateCrash(
  CrashConfig cfg, {
  required double target,
  int rounds = 50,
  double stake = 1,
  double bankroll = 20,
  int paths = 5000,
  int seed = 23,
}) {
  final p = cfg.survival(target);
  final rnd = seeded(seed);
  final profits = <double>[];
  var ruined = 0;
  for (var k = 0; k < paths; k++) {
    var bank = bankroll;
    for (var i = 0; i < rounds; i++) {
      if (bank < stake) {
        ruined++;
        break;
      }
      bank += rnd.nextDouble() < p ? (target - 1) * stake : -stake;
    }
    profits.add(bank - bankroll);
  }
  return MonteCarloResult(
    target: target,
    rounds: rounds,
    paths: paths,
    stake: stake,
    bankroll: bankroll,
    meanProfit: mean(profits),
    sdProfit: stdDev(profits),
    p5: quantile(profits, 0.05),
    p95: quantile(profits, 0.95),
    probProfit: profits.where((v) => v > 0).length / paths,
    probRuin: ruined / paths,
    exactMean: rounds * stake * (p * target - 1),
  );
}

/// RTP ESTIMÉ à partir des parties observées, pour un jeu dont le RTP n'est
/// pas publié. Sous la loi P(M ≥ x) = RTP / x, on a RTP = x · P(M ≥ x) pour
/// tout x : on l'estime à x0 = 1,2 (seuil bas : variance la plus faible, loin
/// de l'arrondi à ×1,00), avec l'intervalle de Wilson à 95 % multiplié par x0.
/// Renvoie null sous [minRounds] parties.
({double rtp, double low, double high, int n})? estimateCrashRtp(
  List<double> rounds, {
  double x0 = 1.2,
  int minRounds = 200,
}) {
  final xs = [
    for (final m in rounds)
      if (m.isFinite && m >= 1) m,
  ];
  if (xs.length < minRounds) return null;
  final k = xs.where((m) => m >= x0 - 1e-9).length;
  final ci = wilson(k, xs.length);
  return (rtp: x0 * k / xs.length, low: x0 * ci.low, high: x0 * ci.high, n: xs.length);
}
