/// Statut d'une valeur utilisée par les moteurs du Casino.
///
/// Toute valeur affichée ou utilisée porte l'un de ces statuts. Une
/// hypothèse n'est JAMAIS présentée comme une donnée officielle.
library;

enum ValueStatus {
  /// Confirmée par une source fiable (page de l'éditeur, fiche du jeu).
  official,

  /// Obtenue par une formule vérifiable à partir de valeurs confirmées.
  calculated,

  /// Obtenue par une estimation statistique sur des parties observées.
  estimated,

  /// Valeur provisoire choisie pour faire fonctionner le moteur.
  hypothesis,

  /// Aucune information suffisamment fiable.
  unknown,
}

extension ValueStatusText on ValueStatus {
  String get label => switch (this) {
        ValueStatus.official => 'OFFICIELLE',
        ValueStatus.calculated => 'CALCULÉE',
        ValueStatus.estimated => 'ESTIMÉE',
        ValueStatus.hypothesis => 'HYPOTHÈSE',
        ValueStatus.unknown => 'INCONNUE',
      };

  String get meaning => switch (this) {
        ValueStatus.official => 'Confirmée par une source fiable',
        ValueStatus.calculated => 'Obtenue par une formule vérifiable',
        ValueStatus.estimated => 'Estimée statistiquement sur des parties observées',
        ValueStatus.hypothesis => 'Valeur provisoire, à remplacer par la valeur du jeu',
        ValueStatus.unknown => 'Aucune information fiable',
      };

  /// Valeur confirmée (officielle ou calculée à partir de valeurs confirmées).
  bool get confirmed => this == ValueStatus.official || this == ValueStatus.calculated;
}

/// Statut d'un résultat calculé à partir de plusieurs valeurs : le plus
/// faible de leurs statuts (un calcul fait sur une hypothèse reste une
/// hypothèse). Une valeur calculée à partir de valeurs officielles est
/// « calculée ».
ValueStatus derivedStatus(Iterable<ValueStatus> inputs) {
  var worst = ValueStatus.calculated;
  for (final s in inputs) {
    if (s.index > worst.index) worst = s;
  }
  return worst;
}
