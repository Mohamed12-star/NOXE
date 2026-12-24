/// Évaluation de stratégies de sortie pour les jeux Crash.
///
/// Une stratégie = mise fixe, encaissement automatique à une cible x, une
/// session de R parties avec une bankroll de départ, et éventuellement un
/// stop-loss / un objectif de gain. Aucune progression de mise (martingale,
/// d'Alembert…) n'est proposée : elles ne changent pas l'espérance et
/// augmentent fortement le risque de ruine.
///
/// THÉORIE (session sans arrêt anticipé ni ruine)
/// Gain d'une partie : G = s·(x·1{M ≥ x} − 1), p = r/x.
///     E[G] = s·(r − 1)                 (identique pour toute cible)
///     Var[G] = s²·x²·p·(1 − p) = s²·r·(x − r)
/// Sur R parties indépendantes : E = R·s·(r − 1), σ = s·√(R·r·(x − r)).
/// La cible ne change que la DISPERSION, jamais l'espérance.
library;

import 'dart:math' as math;

import 'simulation_lab.dart';
import 'stats.dart';

class StrategySpec {
  final double target, stake, bankroll;
  final int rounds;

  /// Arrêt si la perte atteint ce montant (null = pas d'arrêt).
  final double? stopLoss;

  /// Arrêt si le gain atteint ce montant (null = pas d'arrêt).
  final double? takeProfit;

  const StrategySpec({
    required this.target,
    this.stake = 1,
    this.bankroll = 50,
    this.rounds = 100,
    this.stopLoss,
    this.takeProfit,
  });
}

class SessionOutcome {
  final double profit, maxDrawdown;
  final int bets;
  final bool ruined;

  const SessionOutcome(this.profit, this.maxDrawdown, this.bets, this.ruined);
}

/// Joue une session sur une suite de multiplicateurs (réels ou simulés).
SessionOutcome playSession(Iterable<double> multipliers, StrategySpec s) {
  var bank = s.bankroll, peak = s.bankroll, dd = 0.0;
  var bets = 0;
  var ruined = false;
  for (final m in multipliers) {
    if (bets >= s.rounds) break;
    if (bank < s.stake) {
      ruined = true;
      break;
    }
    final pl = bank - s.bankroll;
    if (s.stopLoss != null && pl <= -s.stopLoss!) break;
    if (s.takeProfit != null && pl >= s.takeProfit!) break;
    bank += m >= s.target ? (s.target - 1) * s.stake : -s.stake;
    bets++;
    if (bank > peak) peak = bank;
    if (peak - bank > dd) dd = peak - bank;
  }
  if (!ruined && bank < s.stake && bets < s.rounds) ruined = true;
  return SessionOutcome(bank - s.bankroll, dd, bets, ruined);
}

class StrategyReport {
  final StrategySpec spec;

  /// « simulation » ou « historique ».
  final String source;
  final int scenarios;
  final double theoryMean, theorySd;
  final double meanProfit, sdProfit;
  final ({double low, double high}) meanCi;
  final double probLoss, probRuin, meanDrawdown, p95Drawdown, meanBets;

  const StrategyReport({
    required this.spec,
    required this.source,
    required this.scenarios,
    required this.theoryMean,
    required this.theorySd,
    required this.meanProfit,
    required this.sdProfit,
    required this.meanCi,
    required this.probLoss,
    required this.probRuin,
    required this.meanDrawdown,
    required this.p95Drawdown,
    required this.meanBets,
  });

  /// Gain moyen par mise engagée.
  double get returnPerBet => meanBets == 0 ? 0 : meanProfit / (meanBets * spec.stake);
}

({double mean, double sd}) strategyTheory(StrategySpec s, double rtp) {
  final p = math.min(1.0, rtp / s.target);
  return (mean: s.rounds * s.stake * (p * s.target - 1), sd: s.stake * s.target * math.sqrt(s.rounds * p * (1 - p)));
}

StrategyReport _report(StrategySpec s, double rtp, String source, List<SessionOutcome> out) {
  final profits = [for (final o in out) o.profit];
  final dds = [for (final o in out) o.maxDrawdown];
  final th = strategyTheory(s, rtp);
  final m = mean(profits), sd = out.length > 1 ? stdDev(profits) : 0.0;
  final h = out.isEmpty ? 0.0 : z95 * sd / math.sqrt(out.length);
  return StrategyReport(
    spec: s,
    source: source,
    scenarios: out.length,
    theoryMean: th.mean,
    theorySd: th.sd,
    meanProfit: m,
    sdProfit: sd,
    meanCi: (low: m - h, high: m + h),
    probLoss: out.where((o) => o.profit < 0).length / out.length,
    probRuin: out.where((o) => o.ruined).length / out.length,
    meanDrawdown: mean(dds),
    p95Drawdown: quantile(dds, 0.95),
    meanBets: mean([for (final o in out) o.bets.toDouble()]),
  );
}

/// Sessions simulées selon la loi du jeu (graine fixe : reproductible).
StrategyReport simulateStrategy(
  StrategySpec s, {
  required double rtp,
  int paths = 5000,
  int seed = 23,
  double cap = 1e6,
}) {
  final rnd = seeded(seed);
  final out = <SessionOutcome>[
    for (var k = 0; k < paths; k++) playSession(Iterable.generate(s.rounds, (_) => sampleCrash(rnd, rtp, cap: cap)), s),
  ];
  return _report(s, rtp, 'simulation', out);
}

/// Sessions rejouées sur les parties réellement observées, découpées en
/// tranches consécutives et sans chevauchement de [StrategySpec.rounds]
/// parties (ordre chronologique conservé). Null s'il n'y a pas assez de
/// parties pour une seule session.
StrategyReport? backtestStrategy(List<double> history, StrategySpec s, {required double rtp}) {
  final sessions = history.length ~/ s.rounds;
  if (sessions < 1) return null;
  final out = <SessionOutcome>[
    for (var k = 0; k < sessions; k++) playSession(history.sublist(k * s.rounds, (k + 1) * s.rounds), s),
  ];
  return _report(s, rtp, 'historique', out);
}
