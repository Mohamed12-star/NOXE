/// Les formules d'abonnement VIP.
///
/// Colle ici tes liens de paiement Chariow. Tant qu'un lien est vide, le
/// bouton correspondant affiche « bientôt disponible ».
class VipPlan {
  final String id;
  final String title;
  final int days;

  /// Texte du prix affiché sur le bouton (ex: '2 000 FCFA'). Peut rester vide.
  final String priceLabel;

  /// Lien de paiement Chariow (https://...). Vide = pas encore disponible.
  final String paymentUrl;

  const VipPlan({
    required this.id,
    required this.title,
    required this.days,
    this.priceLabel = '',
    this.paymentUrl = '',
  });
}

const VipPlan kWeeklyPlan = VipPlan(
  id: 'week',
  title: 'Hebdomadaire',
  days: 7,
  priceLabel: '1 500 FCFA',
  paymentUrl: 'https://bnlhgscw.mychariow.online/prd_5egez6li/checkout',
);

const VipPlan kMonthlyPlan = VipPlan(
  id: 'month',
  title: 'Mensuel',
  days: 30,
  priceLabel: '5 000 FCFA',
  paymentUrl: 'https://bnlhgscw.mychariow.online/prd_z0w12sjk/checkout',
);

const List<VipPlan> kVipPlans = [kWeeklyPlan, kMonthlyPlan];
