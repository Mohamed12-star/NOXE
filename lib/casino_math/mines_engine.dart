/// Moteur des jeux « Mines » (grille de N cases dont m cachent une mine).
///
/// RÈGLES MODÉLISÉES
/// Les m mines sont placées uniformément au hasard parmi les N cases avant la
/// partie. Le joueur découvre des cases une par une et peut encaisser à tout
/// moment ; une mine fait perdre la mise.
///
/// LOI EXACTE (hypergéométrique)
/// Survivre à k cases découvertes :
///     P(k) = C(N − m, k) / C(N, k) = Π_{i=0}^{k−1} (N − m − i) / (N − i)
/// Multiplicateur « équitable à RTP r » : M(k) = r / P(k), d'où une espérance
/// E = P(k)·M(k) − 1 = r − 1 pour tout k. Variance du gain pour 1 misé :
///     Var = M(k)²·P(k)·(1 − P(k)).
///
/// N, m et r dépendent de l'éditeur et du choix du joueur (nombre de mines) :
/// l'admin doit les recopier depuis la fiche du jeu. Si l'éditeur publie ses
/// propres multiplicateurs, ce sont eux qui comptent ; le moteur affiche alors
/// le RTP qu'ils impliquent : P(k)·M(k).
library;

import 'dart:math' as math;

class MinesConfig {
  final int cells;
  final int mines;
  final double rtp;

  const MinesConfig({this.cells = 25, this.mines = 3, this.rtp = 0.97});

  bool get valid => cells >= 2 && mines >= 1 && mines < cells && rtp > 0 && rtp < 1;

  /// Nombre maximal de cases sûres à découvrir.
  int get maxPicks => cells - mines;

  /// P(survivre à k cases) — produit exact, sans factorielles.
  double survival(int k) {
    if (k <= 0) return 1;
    if (k > maxPicks) return 0;
    var p = 1.0;
    for (var i = 0; i < k; i++) {
      p *= (cells - mines - i) / (cells - i);
    }
    return p;
  }

  double multiplier(int k) => rtp / survival(k);

  /// Écart-type du gain pour 1 misé en encaissant après k cases.
  double sdPerBet(int k) {
    final p = survival(k), m = multiplier(k);
    return m * math.sqrt(p * (1 - p));
  }
}

class MinesStep {
  final int picks;
  final double survival, multiplier, expectedValue, sd;

  const MinesStep(this.picks, this.survival, this.multiplier, this.expectedValue, this.sd);
}

/// Tableau complet : chaque nombre de cases découvertes.
List<MinesStep> minesTable(MinesConfig c) => [
  for (var k = 1; k <= c.maxPicks; k++)
    MinesStep(k, c.survival(k), c.multiplier(k), c.survival(k) * c.multiplier(k) - 1, c.sdPerBet(k)),
];
