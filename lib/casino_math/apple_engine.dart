/// Moteur statistique d'Apple of Fortune (et des jeux à grille du même type).
///
/// RÈGLES DU JEU ET MODÈLE THÉORIQUE
/// Le joueur monte rangée par rangée ; à la rangée r il choisit une case parmi
/// Cᵣ, dont Lᵣ sont perdantes (pomme pourrie). Le générateur place les cases
/// perdantes au hasard, indépendamment du choix du joueur et des parties
/// précédentes. Donc, pour chaque rangée :
///     P(case perdante) = Lᵣ / Cᵣ, IDENTIQUE pour toutes les cases ;
///     P(survivre à la rangée r) = sᵣ = (Cᵣ − Lᵣ) / Cᵣ ;
///     P(atteindre et passer la rangée k) = Sₖ = Π_{r ≤ k} sᵣ.
/// Si le jeu affiche un multiplicateur mₖ pour la rangée k, encaisser après k
/// rapporte mₖ avec probabilité Sₖ : espérance Eₖ = Sₖ·mₖ − 1 et RTP implicite
/// Sₖ·mₖ (souvent ≈ 0,95–0,97 : la marge du casino).
///
/// CE QUE FAIT LE MOTEUR
/// Avec les positions perdantes observées (rangée + cases révélées) :
/// 1. fréquence de chaque case, IC de Wilson, test du χ² d'uniformité avec
///    correction de Bonferroni (plusieurs rangées testées) ;
/// 2. test de répétition : les cases perdantes d'une partie se retrouvent-elles
///    plus que par hasard à la partie suivante (loi hypergéométrique) ?
/// Une case n'est JAMAIS désignée comme gagnante : sous la loi du jeu, toutes
/// les cases ont le même risque, et le passé ne renseigne pas sur la suite.
library;

import 'dart:math' as math;

import 'stats.dart';

class AppleRow {
  final int cells, losing;

  /// Multiplicateur affiché par le jeu pour cette rangée (0 si non renseigné).
  final double multiplier;

  const AppleRow({required this.cells, required this.losing, this.multiplier = 0});

  double get survival => (cells - losing) / cells;
  double get risk => losing / cells;

  Map<String, dynamic> toJson() => {'cells': cells, 'losing': losing, 'multiplier': multiplier};

  factory AppleRow.fromJson(Map<String, dynamic> j) => AppleRow(
    cells: (j['cells'] as num?)?.toInt() ?? 5,
    losing: (j['losing'] as num?)?.toInt() ?? 1,
    multiplier: (j['multiplier'] as num?)?.toDouble() ?? 0,
  );

  bool get valid => cells >= 2 && losing >= 1 && losing < cells;
}

/// Une observation : à la rangée `row` (1 = la plus basse), les cases
/// perdantes révélées étaient `losingCells` (numérotées de 1 à C).
class AppleObservation {
  final int row;
  final List<int> losingCells;
  const AppleObservation(this.row, this.losingCells);
}

class RowTheory {
  final int row;
  final AppleRow rules;
  final double cumulativeSurvival;

  const RowTheory(this.row, this.rules, this.cumulativeSurvival);

  /// Espérance pour 1 misé si l'on encaisse après cette rangée (NaN sans multiplicateur).
  double get expectedValue => rules.multiplier > 0 ? cumulativeSurvival * rules.multiplier - 1 : double.nan;
  double get impliedRtp => rules.multiplier > 0 ? cumulativeSurvival * rules.multiplier : double.nan;
}

class CellStat {
  final int cell, losingCount, n;
  final double expected; // probabilité théorique L/C
  final ({double low, double high}) ci;
  const CellStat(this.cell, this.losingCount, this.n, this.expected, this.ci);
  double get frequency => n == 0 ? double.nan : losingCount / n;
}

class RowObserved {
  final int row, n;
  final List<CellStat> cells;
  final ({double stat, int df, double p})? uniformity;

  /// p-valeur corrigée de Bonferroni (× nombre de rangées testées).
  final double adjustedP;

  /// Répétition des cases perdantes d'une partie à la suivante.
  final int pairs;
  final double meanOverlap, expectedOverlap, repeatP;

  const RowObserved({
    required this.row,
    required this.n,
    required this.cells,
    required this.uniformity,
    required this.adjustedP,
    required this.pairs,
    required this.meanOverlap,
    required this.expectedOverlap,
    required this.repeatP,
  });

  bool get uniformLooksOk => uniformity == null || adjustedP >= 0.05;
  bool get noRepeatEffect => pairs < 10 || repeatP >= 0.05;
}

class AppleAnalysis {
  final List<RowTheory> theory;
  final List<RowObserved> observed;
  final int n;
  final String algorithm;

  const AppleAnalysis(this.theory, this.observed, this.n, this.algorithm);

  bool get looksFair => observed.every((r) => r.uniformLooksOk && r.noRepeatEffect);
}

/// Observations minimales sur une rangée pour tester l'uniformité.
const minObservationsPerRow = 20;

AppleAnalysis analyzeApple(List<AppleRow> rows, List<AppleObservation> observations) {
  final theory = <RowTheory>[];
  var s = 1.0;
  for (var i = 0; i < rows.length; i++) {
    s *= rows[i].survival;
    theory.add(RowTheory(i + 1, rows[i], s));
  }

  final testedRows = <int>{
    for (var r = 1; r <= rows.length; r++)
      if (observations.where((o) => o.row == r).length >= minObservationsPerRow) r,
  };

  final observed = <RowObserved>[];
  for (var r = 1; r <= rows.length; r++) {
    final rule = rows[r - 1];
    final obs = [
      for (final o in observations)
        if (o.row == r && o.losingCells.isNotEmpty && o.losingCells.every((c) => c >= 1 && c <= rule.cells)) o,
    ];
    if (obs.isEmpty) continue;
    final n = obs.length;
    final counts = List.filled(rule.cells, 0);
    for (final o in obs) {
      for (final c in o.losingCells.toSet()) {
        counts[c - 1]++;
      }
    }
    final cells = [for (var c = 0; c < rule.cells; c++) CellStat(c + 1, counts[c], n, rule.risk, wilson(counts[c], n))];
    // Uniformité : chaque case doit être perdante dans L/C des parties.
    // On teste la répartition des Σ = n·L positions perdantes entre les C cases
    // (probabilité 1/C chacune).
    final uniformity = n >= minObservationsPerRow
        ? chiSquareGof(counts, List.filled(rule.cells, 1 / rule.cells))
        : null;
    final adjusted = uniformity == null ? 1.0 : math.min(1.0, uniformity.p * math.max(1, testedRows.length));

    // Répétition : nombre de cases perdantes communes entre deux parties
    // consécutives. Sous indépendance, loi hypergéométrique :
    // E = L²/C, Var = L·(L/C)·((C−L)/C)·((C−L)/(C−1)).
    final l = rule.losing, cN = rule.cells;
    var pairs = 0, overlapSum = 0;
    for (var i = 1; i < obs.length; i++) {
      final a = obs[i - 1].losingCells.toSet(), b = obs[i].losingCells.toSet();
      overlapSum += a.intersection(b).length;
      pairs++;
    }
    final e = l * l / cN;
    final v = l * (l / cN) * ((cN - l) / cN) * ((cN - l) / (cN - 1));
    final z = (pairs == 0 || v == 0) ? 0.0 : (overlapSum - pairs * e) / math.sqrt(pairs * v);

    observed.add(
      RowObserved(
        row: r,
        n: n,
        cells: cells,
        uniformity: uniformity,
        adjustedP: adjusted,
        pairs: pairs,
        meanOverlap: pairs == 0 ? double.nan : overlapSum / pairs,
        expectedOverlap: e,
        repeatP: twoSidedP(z),
      ),
    );
  }

  return AppleAnalysis(
    theory,
    observed,
    observations.length,
    'Loi uniforme du jeu (P = L / C par case) + χ² d\'uniformité et test de répétition',
  );
}
