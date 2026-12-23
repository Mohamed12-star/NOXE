/// Les formules d'abonnement VIP, payées via SasPay.
///
/// Les prix et les commissions de parrainage font foi côté serveur
/// (server/lib/rules.js) : les valeurs ci-dessous ne servent qu'à l'affichage.
class VipPlan {
  final String id;
  final String title;
  final int days;

  /// Texte du prix affiché sur le bouton (ex: '1 500 FCFA').
  final String priceLabel;

  /// Gain du parrain quand un filleul prend cette formule pour la 1re fois.
  final int commission;

  const VipPlan({
    required this.id,
    required this.title,
    required this.days,
    required this.priceLabel,
    required this.commission,
  });
}

const VipPlan kWeeklyPlan = VipPlan(
  id: 'week',
  title: 'Hebdomadaire',
  days: 7,
  priceLabel: '1 500 FCFA',
  commission: 500,
);

const VipPlan kMonthlyPlan = VipPlan(
  id: 'month',
  title: 'Mensuel',
  days: 30,
  priceLabel: '5 000 FCFA',
  commission: 1000,
);

const List<VipPlan> kVipPlans = [kWeeklyPlan, kMonthlyPlan];

/// Retrait minimum du portefeuille de parrainage (FCFA).
const int kMinWithdrawal = 2000;
