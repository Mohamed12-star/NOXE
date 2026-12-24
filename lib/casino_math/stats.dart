/// Bibliothèque statistique du Casino N23 (Dart pur, sans dépendance).
///
/// Chaque fonction documente sa formule. Les moteurs (crash_engine.dart,
/// apple_engine.dart) n'utilisent que ce qui correspond aux règles du jeu.
library;

import 'dart:math' as math;

// ------------------------------------------------------------ descriptifs

/// Moyenne : x̄ = Σxᵢ / n.
double mean(List<double> xs) => xs.isEmpty ? double.nan : xs.reduce((a, b) => a + b) / xs.length;

/// Variance non biaisée : s² = Σ(xᵢ − x̄)² / (n − 1).
double variance(List<double> xs) {
  if (xs.length < 2) return double.nan;
  final m = mean(xs);
  var s = 0.0;
  for (final x in xs) {
    s += (x - m) * (x - m);
  }
  return s / (xs.length - 1);
}

/// Écart-type : s = √s².
double stdDev(List<double> xs) => math.sqrt(variance(xs));

/// Quantile empirique (interpolation linéaire, type 7), q ∈ [0, 1].
double quantile(List<double> xs, double q) {
  if (xs.isEmpty) return double.nan;
  final s = [...xs]..sort();
  final h = (s.length - 1) * q;
  final lo = h.floor(), hi = h.ceil();
  return s[lo] + (h - lo) * (s[hi] - s[lo]);
}

// ------------------------------------------------------------ loi normale

/// Fonction de répartition de la loi normale centrée réduite Φ(z),
/// via erf (approximation d'Abramowitz-Stegun 7.1.26, erreur < 1,5e-7).
double normalCdf(double z) => 0.5 * (1 + _erf(z / math.sqrt2));

double _erf(double x) {
  final sign = x < 0 ? -1.0 : 1.0;
  x = x.abs();
  const a1 = 0.254829592, a2 = -0.284496736, a3 = 1.421413741, a4 = -1.453152027, a5 = 1.061405429, p = 0.3275911;
  final t = 1 / (1 + p * x);
  final y = 1 - (((((a5 * t + a4) * t) + a3) * t + a2) * t + a1) * t * math.exp(-x * x);
  return sign * y;
}

/// p-valeur bilatérale d'une statistique z : 2·(1 − Φ(|z|)).
double twoSidedP(double z) => 2 * (1 - normalCdf(z.abs()));

/// Quantile 0,975 de la loi normale (intervalles à 95 %).
const z95 = 1.959963984540054;

// ------------------------------------------------------------ proportions

/// Intervalle de confiance de Wilson à 95 % d'une proportion k/n :
/// (p̂ + z²/2n ± z·√(p̂(1−p̂)/n + z²/4n²)) / (1 + z²/n).
/// Préféré à l'intervalle de Wald, faux pour les petites tailles et p proche de 0.
({double low, double high}) wilson(int k, int n, {double z = z95}) {
  if (n == 0) return (low: 0, high: 1);
  final p = k / n;
  final z2 = z * z;
  final denom = 1 + z2 / n;
  final center = p + z2 / (2 * n);
  final margin = z * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n));
  return (low: math.max(0, (center - margin) / denom), high: math.min(1, (center + margin) / denom));
}

/// Loi binomiale : P(X = k) = C(n,k)·pᵏ·(1−p)ⁿ⁻ᵏ (calcul en log pour la stabilité).
double binomialPmf(int k, int n, double p) {
  if (k < 0 || k > n) return 0;
  if (p <= 0) return k == 0 ? 1 : 0;
  if (p >= 1) return k == n ? 1 : 0;
  return math.exp(_logChoose(n, k) + k * math.log(p) + (n - k) * math.log(1 - p));
}

double _logChoose(int n, int k) => _lgamma(n + 1.0) - _lgamma(k + 1.0) - _lgamma(n - k + 1.0);

/// Test binomial exact bilatéral de H0 : « la vraie proportion vaut p0 ».
/// p-valeur = somme des P(X = i) inférieures ou égales à P(X = k).
double binomialTest(int k, int n, double p0) {
  if (n == 0) return 1;
  final pk = binomialPmf(k, n, p0);
  var total = 0.0;
  for (var i = 0; i <= n; i++) {
    final pi = binomialPmf(i, n, p0);
    if (pi <= pk * (1 + 1e-7)) total += pi;
  }
  return math.min(1, total);
}

/// Loi géométrique : P(première réussite au k-ième essai) = (1−p)ᵏ⁻¹·p.
/// Sert à la « série la plus longue attendue » : sous indépendance, la plus
/// longue série d'échecs sur n essais est d'environ log(n·p) / −log(1−p).
double geometricPmf(int k, double p) => k < 1 ? 0 : math.pow(1 - p, k - 1) * p;

double expectedLongestRun(int n, double pFail) {
  if (n <= 0 || pFail <= 0 || pFail >= 1) return 0;
  return math.log(n * (1 - pFail)) / -math.log(pFail);
}

// ------------------------------------------------------------ gamma, χ²

/// log Γ(x) (approximation de Lanczos, g = 7).
double _lgamma(double x) {
  const c = [
    0.99999999999980993,
    676.5203681218851,
    -1259.1392167224028,
    771.32342877765313,
    -176.61502916214059,
    12.507343278686905,
    -0.13857109526572012,
    9.9843695780195716e-6,
    1.5056327351493116e-7,
  ];
  if (x < 0.5) return math.log(math.pi / math.sin(math.pi * x)) - _lgamma(1 - x);
  x -= 1;
  var a = c[0];
  final t = x + 7.5;
  for (var i = 1; i < 9; i++) {
    a += c[i] / (x + i);
  }
  return 0.5 * math.log(2 * math.pi) + (x + 0.5) * math.log(t) - t + math.log(a);
}

/// Fonction gamma incomplète régularisée supérieure Q(a, x) = Γ(a, x) / Γ(a)
/// (série si x < a + 1, fraction continue sinon — Numerical Recipes 6.2).
double _gammaQ(double a, double x) {
  if (x <= 0) return 1;
  if (x < a + 1) {
    var sum = 1 / a, term = sum, ap = a;
    for (var i = 0; i < 500; i++) {
      ap += 1;
      term *= x / ap;
      sum += term;
      if (term.abs() < sum.abs() * 1e-14) break;
    }
    return 1 - sum * math.exp(-x + a * math.log(x) - _lgamma(a));
  }
  var b = x + 1 - a, c = 1 / 1e-300, d = 1 / b, h = d;
  for (var i = 1; i < 500; i++) {
    final an = -i * (i - a);
    b += 2;
    d = an * d + b;
    if (d.abs() < 1e-300) d = 1e-300;
    c = b + an / c;
    if (c.abs() < 1e-300) c = 1e-300;
    d = 1 / d;
    final del = d * c;
    h *= del;
    if ((del - 1).abs() < 1e-14) break;
  }
  return math.exp(-x + a * math.log(x) - _lgamma(a)) * h;
}

/// p-valeur du χ² à `df` degrés de liberté : P(χ²_df ≥ stat) = Q(df/2, stat/2).
double chiSquareP(double stat, int df) => df <= 0 ? 1 : _gammaQ(df / 2, stat / 2);

/// Test d'adéquation du χ² : χ² = Σ (Oᵢ − Eᵢ)² / Eᵢ, df = classes − 1.
/// Les classes d'effectif attendu < 5 sont fusionnées avec la suivante
/// (condition de validité du test).
({double stat, int df, double p}) chiSquareGof(List<int> observed, List<double> expectedProbs) {
  final n = observed.fold<int>(0, (a, b) => a + b);
  final obs = <double>[], exp = <double>[];
  var o = 0.0, e = 0.0;
  for (var i = 0; i < observed.length; i++) {
    o += observed[i];
    e += expectedProbs[i] * n;
    if (e >= 5 || i == observed.length - 1) {
      obs.add(o);
      exp.add(e);
      o = 0;
      e = 0;
    }
  }
  if (exp.length > 1 && exp.last < 5) {
    obs[obs.length - 2] += obs.removeLast();
    exp[exp.length - 2] += exp.removeLast();
  }
  var stat = 0.0;
  for (var i = 0; i < obs.length; i++) {
    if (exp[i] > 0) stat += (obs[i] - exp[i]) * (obs[i] - exp[i]) / exp[i];
  }
  final df = obs.length - 1;
  return (stat: stat, df: df, p: chiSquareP(stat, df));
}

// ------------------------------------------------------------ indépendance

/// Test des séquences (runs) de Wald-Wolfowitz sur une suite binaire.
/// R = nombre de séries ; sous H0 (indépendance) :
/// E[R] = 2n₁n₀/n + 1, Var[R] = 2n₁n₀(2n₁n₀ − n) / (n²(n − 1)), z = (R − E[R]) / √Var.
({int runs, double expected, double z, double p}) runsTest(List<bool> xs) {
  final n1 = xs.where((x) => x).length, n0 = xs.length - n1, n = xs.length;
  if (n1 == 0 || n0 == 0 || n < 3) return (runs: n == 0 ? 0 : 1, expected: double.nan, z: 0, p: 1);
  var runs = 1;
  for (var i = 1; i < n; i++) {
    if (xs[i] != xs[i - 1]) runs++;
  }
  final e = 2 * n1 * n0 / n + 1;
  final v = 2 * n1 * n0 * (2 * n1 * n0 - n) / (n * n * (n - 1));
  final z = v > 0 ? (runs - e) / math.sqrt(v) : 0.0;
  return (runs: runs, expected: e, z: z, p: twoSidedP(z));
}

/// Autocorrélation d'ordre `lag` : r = Σ(xₜ − x̄)(xₜ₊ₗ − x̄) / Σ(xₜ − x̄)².
/// Sous H0 (bruit blanc), r ≈ N(0, 1/n) : z = r·√n.
({double r, double z, double p}) autocorrelation(List<double> xs, {int lag = 1}) {
  if (xs.length <= lag + 2) return (r: 0, z: 0, p: 1);
  final m = mean(xs);
  var num = 0.0, den = 0.0;
  for (var i = 0; i < xs.length; i++) {
    den += (xs[i] - m) * (xs[i] - m);
    if (i + lag < xs.length) num += (xs[i] - m) * (xs[i + lag] - m);
  }
  final r = den == 0 ? 0.0 : num / den;
  final z = r * math.sqrt(xs.length.toDouble());
  return (r: r, z: z, p: twoSidedP(z));
}

/// Chaîne de Markov à 2 états (succès / échec) : matrice de transition
/// P(état t+1 | état t) estimée par comptage, et test du χ² d'indépendance
/// (tableau 2×2, df = 1) : si p > 0,05, le passé immédiat n'informe pas.
({double pSuccessAfterSuccess, double pSuccessAfterFail, int nAfterSuccess, int nAfterFail, double chi2, double p})
markov2(List<bool> xs) {
  var ss = 0, sf = 0, fs = 0, ff = 0; // état t → état t+1
  for (var i = 0; i + 1 < xs.length; i++) {
    if (xs[i]) {
      xs[i + 1] ? ss++ : sf++;
    } else {
      xs[i + 1] ? fs++ : ff++;
    }
  }
  final nS = ss + sf, nF = fs + ff, n = nS + nF;
  final colS = ss + fs, colF = sf + ff;
  var chi2 = 0.0;
  if (n > 0 && nS > 0 && nF > 0 && colS > 0 && colF > 0) {
    for (final (o, r, c) in [(ss, nS, colS), (sf, nS, colF), (fs, nF, colS), (ff, nF, colF)]) {
      final e = r * c / n;
      chi2 += (o - e) * (o - e) / e;
    }
  }
  return (
    pSuccessAfterSuccess: nS == 0 ? double.nan : ss / nS,
    pSuccessAfterFail: nF == 0 ? double.nan : fs / nF,
    nAfterSuccess: nS,
    nAfterFail: nF,
    chi2: chi2,
    p: chiSquareP(chi2, 1),
  );
}

// ------------------------------------------------------------ scores de prévision

/// Brier Score : moyenne de (p − y)², de 0 (parfait) à 1 ; plus bas = meilleur.
double brier(List<double> probs, List<bool> outcomes) {
  var s = 0.0;
  for (var i = 0; i < probs.length; i++) {
    final y = outcomes[i] ? 1.0 : 0.0;
    s += (probs[i] - y) * (probs[i] - y);
  }
  return probs.isEmpty ? double.nan : s / probs.length;
}

/// Log Loss : −moyenne(y·ln p + (1−y)·ln(1−p)), p borné à [1e-6, 1−1e-6].
double logLoss(List<double> probs, List<bool> outcomes) {
  var s = 0.0;
  for (var i = 0; i < probs.length; i++) {
    final p = probs[i].clamp(1e-6, 1 - 1e-6);
    s += outcomes[i] ? -math.log(p) : -math.log(1 - p);
  }
  return probs.isEmpty ? double.nan : s / probs.length;
}

/// Courbe de calibration : on range les prévisions en `bins` classes et on
/// compare, dans chaque classe, la probabilité moyenne annoncée à la fréquence
/// observée. Un modèle bien calibré suit la diagonale.
List<({double predicted, double observed, int count})> calibration(
  List<double> probs,
  List<bool> outcomes, {
  int bins = 5,
}) {
  final sumP = List.filled(bins, 0.0), sumY = List.filled(bins, 0.0), cnt = List.filled(bins, 0);
  for (var i = 0; i < probs.length; i++) {
    final b = math.min(bins - 1, (probs[i] * bins).floor());
    sumP[b] += probs[i];
    sumY[b] += outcomes[i] ? 1 : 0;
    cnt[b]++;
  }
  return [
    for (var b = 0; b < bins; b++)
      if (cnt[b] > 0) (predicted: sumP[b] / cnt[b], observed: sumY[b] / cnt[b], count: cnt[b]),
  ];
}

// ------------------------------------------------------------ régression logistique

/// Régression logistique : P(y = 1 | x) = σ(w·x + b), σ(t) = 1 / (1 + e⁻ᵗ).
/// Ajustée par descente de gradient sur la log-vraisemblance avec pénalité L2
/// (λ‖w‖²/2) pour limiter le surapprentissage. Caractéristiques standardisées.
class LogisticModel {
  final List<double> weights;
  final double bias;
  final List<double> _mu, _sd;

  LogisticModel._(this.weights, this.bias, this._mu, this._sd);

  static double sigmoid(double t) => 1 / (1 + math.exp(-t));

  factory LogisticModel.fit(
    List<List<double>> x,
    List<bool> y, {
    double l2 = 1.0,
    int iterations = 400,
    double rate = 0.5,
  }) {
    final d = x.isEmpty ? 0 : x.first.length, n = x.length;
    final mu = List.generate(d, (j) => mean([for (final r in x) r[j]]));
    final sd = List.generate(d, (j) {
      final s = stdDev([for (final r in x) r[j]]);
      return s.isNaN || s < 1e-9 ? 1.0 : s;
    });
    final z = [
      for (final r in x) [for (var j = 0; j < d; j++) (r[j] - mu[j]) / sd[j]],
    ];
    final w = List.filled(d, 0.0);
    // Biais initialisé à la fréquence de base (logit de ȳ).
    final base = (y.where((v) => v).length + 0.5) / (n + 1);
    var b = math.log(base / (1 - base));
    for (var it = 0; it < iterations; it++) {
      final gw = List.filled(d, 0.0);
      var gb = 0.0;
      for (var i = 0; i < n; i++) {
        var t = b;
        for (var j = 0; j < d; j++) {
          t += w[j] * z[i][j];
        }
        final err = sigmoid(t) - (y[i] ? 1 : 0);
        gb += err;
        for (var j = 0; j < d; j++) {
          gw[j] += err * z[i][j];
        }
      }
      for (var j = 0; j < d; j++) {
        w[j] -= rate * (gw[j] / n + l2 * w[j] / n);
      }
      b -= rate * gb / n;
    }
    return LogisticModel._(w, b, mu, sd);
  }

  double predict(List<double> features) {
    var t = bias;
    for (var j = 0; j < weights.length; j++) {
      t += weights[j] * (features[j] - _mu[j]) / _sd[j];
    }
    return sigmoid(t);
  }
}

// ------------------------------------------------------------ rééchantillonnage

/// Générateur pseudo-aléatoire à graine fixe : les simulations sont
/// reproductibles (même entrée → même résultat).
math.Random seeded([int seed = 23]) => math.Random(seed);

/// Bootstrap percentile : on rééchantillonne `xs` avec remise B fois,
/// on calcule la statistique à chaque fois, l'IC 95 % = quantiles 2,5 % / 97,5 %.
({double low, double high}) bootstrapCi(
  List<double> xs,
  double Function(List<double>) stat, {
  int b = 1000,
  int seed = 23,
}) {
  if (xs.length < 2) return (low: double.nan, high: double.nan);
  final rnd = seeded(seed);
  final values = <double>[];
  for (var k = 0; k < b; k++) {
    final sample = [for (var i = 0; i < xs.length; i++) xs[rnd.nextInt(xs.length)]];
    values.add(stat(sample));
  }
  return (low: quantile(values, 0.025), high: quantile(values, 0.975));
}

// ------------------------------------------------------------ Kolmogorov-Smirnov (deux échantillons)

/// Probabilité de Kolmogorov Q(λ) = 2 Σ (−1)^{k−1} e^{−2k²λ²}.
double _kolmogorovQ(double lambda) {
  if (lambda < 0.2) return 1;
  var sum = 0.0, sign = 1.0;
  for (var k = 1; k <= 100; k++) {
    final term = sign * math.exp(-2 * k * k * lambda * lambda);
    sum += term;
    if (term.abs() < 1e-12) break;
    sign = -sign;
  }
  return (2 * sum).clamp(0.0, 1.0);
}

/// Test de Kolmogorov-Smirnov à deux échantillons : D = sup |F₁ − F₂|.
/// p-valeur asymptotique avec la correction de Stephens :
/// λ = (√nₑ + 0,12 + 0,11/√nₑ)·D, nₑ = n₁n₂/(n₁ + n₂).
/// Sert à détecter un changement de distribution entre deux périodes.
({double d, double p}) ksTwoSample(List<double> a, List<double> b) {
  if (a.isEmpty || b.isEmpty) return (d: double.nan, p: double.nan);
  final x = [...a]..sort(), y = [...b]..sort();
  var i = 0, j = 0;
  var d = 0.0;
  while (i < x.length && j < y.length) {
    final v = math.min(x[i], y[j]);
    while (i < x.length && x[i] <= v) {
      i++;
    }
    while (j < y.length && y[j] <= v) {
      j++;
    }
    d = math.max(d, (i / x.length - j / y.length).abs());
  }
  final ne = x.length * y.length / (x.length + y.length);
  final sq = math.sqrt(ne);
  return (d: d, p: _kolmogorovQ((sq + 0.12 + 0.11 / sq) * d));
}
