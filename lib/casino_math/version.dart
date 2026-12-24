/// Version des algorithmes du Casino : enregistrée avec chaque analyse pour
/// savoir avec quelle version un résultat a été calculé.
///
/// 1.0.0  moteurs Crash et Apple of Fortune, régression logistique validée.
/// 2.0.0  laboratoire de simulation, comparateur de stratégies, qualité des
///        données et anomalies, vérificateur Provably Fair, moteur Mines.
/// 3.0.0  catalogue des jeux (fiches, RTP officiels vérifiés et sources),
///        moteurs Dice / Coinflip / Double / Thimbles, Mines actif par défaut,
///        validation croisée chronologique et test de dérive (KS).
/// 3.1.0  paris personnalisés (Penalty, Penalty Duel, Go Goal, Punch It),
///        RTP et maximum officiels de Penalty Duel (BGaming).
/// 3.2.0  statut de chaque valeur (officielle, calculée, estimée, hypothèse,
///        inconnue), règles provisoires pour tous les jeux, RTP estimé sur
///        l'historique, validation des paramètres, historique des
///        modifications, modèles Provably Fair génériques.
/// 3.3.0  valeurs ESTIMÉES relevées sur des sites tiers (RTP, maximum) ;
///        échelle réelle d'Apple of Fortune (pourries par rangée calculées) ;
///        Thimbles 1 balle ×2,88 / 2 balles ×1,44 ; cases N23 (Apple, Mines),
///        présentation du jeu et accès réservé au code N23.
library;

const casinoEngineVersion = '3.3.0';
