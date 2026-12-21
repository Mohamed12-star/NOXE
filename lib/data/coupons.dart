import '../models/match_model.dart';

/// Le contenu d'une catégorie : ce qui s'affiche dans RÉCENT et HISTORIQUE.
///
/// Les coupons ne sont plus écrits dans le code : tu les ajoutes depuis
/// l'app (Profil > Gérer les coupons, en admin) et ils sont enregistrés dans
/// Firestore, donc visibles tout de suite chez tous les utilisateurs.
class CategoryCoupons {
  /// Onglet RÉCENT — pronostics en attente de résultat.
  final List<MatchModel> recent;

  /// Onglet HISTORIQUE — pronostics terminés (gagné / perdu).
  final List<MatchModel> history;

  /// Libellé de la date affiché au-dessus de RÉCENT.
  final String recentDateLabel;

  /// Libellé de la date affiché au-dessus de HISTORIQUE.
  final String historyDateLabel;

  /// Bookmaker et code du coupon (facultatifs). Vides = rien n'est affiché.
  final String bookmaker;
  final String bookingCode;

  const CategoryCoupons({
    required this.recent,
    required this.history,
    required this.recentDateLabel,
    required this.historyDateLabel,
    this.bookmaker = '',
    this.bookingCode = '',
  });
}
