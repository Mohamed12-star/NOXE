# Moteur mathématique du Casino N23

Ce document décrit le moteur d'analyse de la rubrique Casino : ce qu'il calcule, avec quelles formules, et ce qu'il ne peut pas faire.

## Principe

Les jeux concernés (Aviator, JetX, Lucky Jet, Spaceman, Apple of Fortune…) utilisent un générateur aléatoire indépendant (« provably fair »). Chaque partie est tirée sans lien avec les précédentes. Le moteur ne prédit donc pas la prochaine partie. Il fait trois choses :

- il donne la probabilité exacte de chaque issue selon la loi du jeu, avec les risques et l'espérance ;
- il vérifie, sur des parties réellement observées, que le jeu suit bien cette loi et que les parties sont indépendantes ;
- il teste honnêtement un modèle prédictif sur des données futures et affiche le résultat, y compris quand ce modèle ne fait pas mieux qu'une référence simple, ce qui est le cas attendu.

Aucune donnée n'est inventée. Seul l'admin enregistre les parties observées. Les données simulées servent uniquement aux tests automatiques (`test/casino_math_test.dart`).

## Organisation du code

| Fichier | Rôle |
|---|---|
| `lib/casino_math/stats.dart` | Bibliothèque statistique (Dart pur) |
| `lib/casino_math/crash_engine.dart` | Moteur des jeux Crash |
| `lib/casino_math/apple_engine.dart` | Moteur des grilles par rangées (Apple of Fortune) |
| `lib/casino_math/mines_engine.dart` | Moteur Mines (loi hypergéométrique) |
| `lib/casino_math/simulation_lab.dart` | Laboratoire de simulation (Crash, Apple, Mines) |
| `lib/casino_math/strategy_lab.dart` | Évaluation des stratégies de sortie |
| `lib/casino_math/anomaly.dart` | Qualité des données et anomalies |
| `lib/casino_math/provably_fair.dart` | Vérificateur cryptographique |
| `lib/casino_math/version.dart` | Version des algorithmes (enregistrée avec chaque analyse) |
| `lib/widgets/casino_lab_view.dart` | Onglet « Labo » de l'admin |
| `lib/services/casino_data_repository.dart` | Firestore : réglages, parties, analyses |
| `lib/widgets/casino_analysis_view.dart` | Cote affichée aux membres, vue détaillée de l'admin |
| `lib/widgets/casino_charts.dart` | Histogramme, calibration, barres de probabilité |
| `lib/screens/admin_casino_data_screen.dart` | Administration : données, réglages, aperçu, performances |

Les données Firestore sont rangées ainsi :

- `casino_games/{bookmaker_jeu}` : les réglages du moteur (type, RTP, cibles, grille, modèles activés) ;
- `casino_games/{bookmaker_jeu}/rounds` : les parties observées ;
- `casino_analyses` : l'historique des analyses.

Chaque bookmaker a ses propres données, parce que le RTP d'un même jeu peut différer d'un bookmaker à l'autre.

L'accès est inclus dans le VIP : la rubrique Casino est déjà réservée aux membres VIP, et aucune analyse n'est débitée. Le calcul se fait sur l'appareil du membre, en moins d'une seconde pour 5 000 parties.

## Jeux Crash

**Loi du jeu.** Pour un RTP r (taux de redistribution annoncé par l'éditeur) :

- P(M ≥ x) = r / x pour x > 1 ;
- P(M = 1,00) = 1 − r.

**Espérance.** Si l'on mise 1 en encaissant à x, l'espérance vaut E = (r / x) · x − 1 = r − 1. Elle est identique pour toutes les cibles : environ −3 % par mise quand r = 97 %. Viser plus haut change le risque, pas la perte moyenne.

**Fréquences observées.**
- La fréquence est p̂ = k / n.
- L'intervalle de Wilson à 95 % vaut (p̂ + z²/2n ± z·√(p̂(1−p̂)/n + z²/4n²)) / (1 + z²/n), avec z = 1,96.
- Un test binomial exact compare p̂ à r / x.

**Distribution.** On répartit les parties en classes : [1 ; 1,2), [1,2 ; 1,5), [1,5 ; 2), [2 ; 3), [3 ; 5), [5 ; 10) et ≥ 10. Un test du χ² d'adéquation, χ² = Σ (O − E)² / E, les compare à la loi théorique. Les classes dont l'effectif attendu est inférieur à 5 sont fusionnées.

**RTP implicite.** Au seuil principal x, on estime x · p̂, avec son intervalle de confiance.

**Tests d'indépendance**, sur l'indicateur « M ≥ cible principale » :

- **Séries (Wald-Wolfowitz).** E[R] = 2n₁n₀/n + 1 et Var[R] = 2n₁n₀(2n₁n₀ − n) / (n²(n − 1)). On en déduit un z bilatéral.
- **Autocorrélation de ln M au retard 1.** On calcule r, puis z = r·√n.
- **Chaîne de Markov à 2 états.** On estime P(succès | succès précédent) et P(succès | échec précédent), puis on fait un test du χ² d'indépendance sur le tableau 2×2 (1 degré de liberté).
- **Plus longue série d'échecs.** Elle est comparée à log(n·p) / −log(1 − p), qui découle de la loi géométrique.

**Modèle prédictif : régression logistique.**
- Elle calcule P(M ≥ x) = σ(w·f + b).
- Les caractéristiques f sont les 5 dernières issues, le ln des 3 derniers multiplicateurs et la fréquence sur les 10 dernières parties.
- Elle est ajustée par descente de gradient avec une pénalité L2, sur des caractéristiques standardisées.

**Validation.**
- La séparation est chronologique stricte : on entraîne sur les 70 % de parties les plus anciennes et on teste sur les 30 % suivantes.
- On mesure le Brier Score, moyenne de (p − y)², et la Log Loss, −moyenne(y ln p + (1 − y) ln(1 − p)).
- On trace la courbe de calibration en 5 classes.
- On compare à deux références : la fréquence de base apprise sur l'entraînement, et la loi du jeu.
- Le gain est mesuré par 1 − Brier(modèle) / Brier(référence).
- La significativité vient d'un test apparié unilatéral sur les écarts d'erreur quadratique.
- Il y a surapprentissage si le Brier d'entraînement est inférieur au Brier de test moins 0,01.
- Le modèle n'est retenu que s'il bat la référence (p < 0,05) sans surapprentissage. Sinon, la probabilité affichée est celle de la loi du jeu, et l'écran l'indique.
- Il faut au moins 100 parties.

**Monte-Carlo.**
- On simule 5 000 trajectoires avec une graine fixe, donc un résultat reproductible.
- Chaque partie : on mise 1 et on encaisse à la cible ; on gagne (x − 1) avec la probabilité r / x, sinon on perd la mise.
- La bankroll de départ est de 20 mises ; il y a ruine quand on ne peut plus miser.
- Le moteur affiche le résultat moyen, la probabilité de finir gagnant, la probabilité de ruine et l'intervalle 5 %–95 %.
- Il affiche aussi l'espérance exacte sans limite de bankroll : parties × (r − 1).

## Apple of Fortune (grille par rangées)

**Règles.** À la rangée r, il y a Cᵣ cases, dont Lᵣ sont perdantes, placées au hasard. L'admin saisit ces règles telles que le jeu les affiche, avec le multiplicateur mᵣ de chaque rangée. Le moteur ne suppose aucune règle par défaut.

**Calculs.**
- Risque d'une case : Lᵣ / Cᵣ, le même pour toutes les cases d'une rangée.
- Chance de passer la rangée r : sᵣ = (Cᵣ − Lᵣ) / Cᵣ.
- Chance d'arriver jusqu'à la rangée k : Sₖ = Π sᵣ.
- Espérance si l'on encaisse après la rangée k : Sₖ · mₖ − 1.
- RTP implicite : Sₖ · mₖ.

**Contrôle des observations.**
- Chaque observation donne une rangée et les cases perdantes révélées.
- Pour chaque case, on calcule sa fréquence d'être perdante et l'intervalle de Wilson.
- Un test du χ² d'uniformité est fait par rangée, à partir de 20 observations, avec une correction de Bonferroni sur le nombre de rangées testées.
- **Répétition.** On compte les cases perdantes communes entre deux parties consécutives. Sous indépendance, c'est une loi hypergéométrique d'espérance L²/C et de variance L·(L/C)·((C−L)/C)·((C−L)/(C−1)). On en déduit un z bilatéral.
- Le moteur ne désigne jamais une case comme gagnante. Un écart détecté est présenté comme « à vérifier » : souvent le hasard sur peu de données, ou une erreur de saisie.

## Cote affichée aux membres

Les membres ne voient qu'une valeur, la « Cote N23 ». C'est la cote la plus haute que le jeu atteint au moins **8 fois sur 10** d'après sa loi (`coteSafety = 0,80`) :

- Crash : la plus haute cible x des réglages telle que RTP / x ≥ 0,80 (×1,20 pour un RTP de 97 % et les cibles par défaut) ;
- Apple of Fortune : le multiplicateur de la plus haute rangée dont la chance cumulée d'arrivée reste ≥ 0,80 ;
- Mines : le multiplicateur après le plus grand nombre k de cases tel que P(k) ≥ 0,80, avec le réglage (nombre de mines et de cases).

Cette cote ne dépend pas des parties précédentes, puisqu'elles ne prédisent pas la suivante. Son espérance reste RTP − 1 par mise, comme toutes les autres cibles. Le détail (probabilités, tests, graphiques) n'est visible que dans l'admin.

## Mines (grille à mines cachées)

N cases, m mines placées uniformément. Survivre à k cases découvertes :

    P(k) = C(N − m, k) / C(N, k) = Π (N − m − i) / (N − i),  i = 0 … k − 1

Multiplicateur équitable à RTP r : M(k) = r / P(k), donc E = r − 1 pour tout k, et Var = M(k)²·P(k)·(1 − P(k)).

Ce moteur n'est jamais attribué automatiquement : N, m et r diffèrent selon l'éditeur. L'admin le choisit dans « Réglages » après avoir vérifié les règles du jeu.

## Laboratoire de simulation (admin, onglet « Labo »)

Les tirages sont **simulés** selon la loi déclarée et toujours étiquetés « SIMULATION ». Ils ne sont jamais mélangés aux parties réelles. On peut lancer 10 000, 100 000, 1 000 000 ou 5 000 000 de simulations. La mémoire utilisée est constante : comptages et histogramme de 4 000 classes en ln M.

Tirage Crash : M = ⌊100·r / U⌋ / 100, avec U uniforme sur ]0, 1], borné à 1 et au multiplicateur maximal. Pour x multiple de 0,01, P(M ≥ x) = P(U ≤ r/x) = r/x exactement.

Résultats affichés :

- fréquence de dépassement de chaque cible, avec son IC de Wilson, la théorie et l'écart standardisé z ;
- distribution par classes et χ² d'adéquation ;
- quantiles simulés (centre de classe, erreur relative < 0,2 %) contre la théorie y = r / (1 − q) ;
- pour un encaissement à x : espérance avec IC à 95 %, écart-type, variance, RTP simulé, écart avec la théorie.

La variance du multiplicateur lui-même est **infinie** : la queue P(M ≥ x) = r/x donne E[M] = ∞. On mesure donc la volatilité du gain d'une stratégie, qui est finie : σ² = x²·p·(1 − p) = r·(x − r).

Apple of Fortune et Mines : fréquence d'atteinte de chaque étape (simulée, IC, théorie) et gain d'un encaissement à l'étape choisie.

## Comparateur de stratégies (Crash)

Mise fixe s, encaissement automatique à x, sessions de R parties, bankroll B, stop-loss facultatif à B/2. Il n'y a **aucune progression de mise** : une martingale ne change pas l'espérance et fait exploser le risque de ruine.

    E[session] = R·s·(r − 1)        σ[session] = s·√(R·r·(x − r))

Pour chaque cible, l'écran compare la théorie à deux mesures :

- **simulation** : 2 000 sessions, graine fixe ;
- **historique** : parties réelles découpées en tranches consécutives de R parties, sans chevauchement et dans l'ordre chronologique.

Indicateurs : gain moyen, écart-type, probabilité de finir en perte, probabilité de ruine, drawdown moyen et au 95e centile, nombre de scénarios. L'espérance est la même pour toutes les cibles ; seuls la dispersion et le risque changent.

## Qualité des données et anomalies

| Contrôle | Indicateur |
|---|---|
| Données manquantes | nombre d'enregistrements sans valeur |
| Valeurs incohérentes | M < 1, non numérique, au-delà du maximum officiel |
| Précision | valeurs à plus de 2 décimales (autre source ou conversion) |
| Double import | bloc de 8 parties identiques présent deux fois |
| Crashs immédiats | test binomial exact de P(M < 1,01) = 1 − r/1,01 |
| Distribution | χ² d'adéquation par classes |
| Écart persistant | fenêtres de 100 parties, test des signes (au-dessus/au-dessous de l'attendu) |
| Apple of Fortune | rangée ou case hors grille, nombre de pommes différent des règles |

Les tests statistiques sont corrigés de Bonferroni (seuil 0,05 / nombre de tests). Une anomalie signale un problème de collecte ou un RTP réel différent ; elle ne rend pas la prochaine partie prévisible.

## Vérificateur Provably Fair

À partir des éléments publics d'une partie **terminée**, l'écran calcule :

1. SHA-256 et SHA-512 de la graine serveur révélée, et les compare à l'empreinte publiée avant la partie ;
2. SHA-512 de la graine serveur suivie des graines client, et la compare à l'empreinte combinée affichée.

La transformation de l'empreinte en multiplicateur est propre à chaque éditeur. Je n'ai pas pu lire la documentation officielle de Spribe (page rendue en JavaScript), donc cette étape n'est pas intégrée : le vérificateur ne recalcule aucun multiplicateur. Aucune graine secrète n'est connue avant sa révélation, et aucune protection n'est contournée.

## Catalogue et fiches techniques

`lib/casino_math/game_catalog.dart` donne pour chaque jeu :

- l'éditeur et la source de cette information ;
- la mécanique, confirmée ou seulement déduite du nom ;
- le RTP et le maximum officiels, avec leur adresse et leur date, sinon `null`, affiché « Non vérifié » ;
- les règles et la formule.

Le RTP utilisé par le moteur porte une origine (`rtpOrigin`) :

- `admin` : relevé dans le jeu ;
- `publisher` : page officielle ;
- `assumption` : 97 % par défaut.

L'onglet admin « Fiche » affiche aussi l'indice de fiabilité et le panneau des probabilités théoriques. Le tableau de bord (bouton en haut de « Gérer le Casino ») liste tous les jeux, avec une recherche et des filtres.

## Jeux à tirage unique

`lib/casino_math/odds_engine.dart`. Chaque pari a une probabilité p et un multiplicateur m :

- E = p·m − 1 ;
- RTP implicite = p·m ;
- σ = m·√(p(1 − p)).

| Jeu | Paris | p | m |
|---|---|---|---|
| Dice | « sous T », T ∈ {5, 10, 20, 25, 50, 75, 80, 90, 95} | T/100 | RTP/p |
| Coinflip | k lancers gagnés de suite, k ≤ 5 | 0,5^k | RTP/p |
| Thimbles | 1 gobelet sur n | 1/n | RTP·n |
| Double | chaque couleur de la roue | cases/total | celui du jeu, saisi par l'admin |
| Paris personnalisés (Penalty…) | chaque pari recopié du jeu | saisie par l'admin | saisi par l'admin |

Pour Double, le RTP n'est pas supposé : il est calculé couleur par couleur. La roue se saisit une couleur par ligne : « Rouge 7 2 ». Une entrée invalide (cases à 0, multiplicateur inférieur à 1, champ manquant) est refusée, et aucun pari n'est calculé.

Cote membre : le plus haut multiplicateur parmi les paris à p ≥ 0,80, sinon le pari le plus probable.

## Validation du modèle prédictif (Crash)

1. **Découpage chronologique 70/30** : le modèle apprend sur le passé et il est jugé sur le futur.
2. **Validation croisée chronologique en 5 plis** (dès 300 parties) : les données sont coupées en 6 blocs consécutifs. Au pli k, le modèle apprend sur les blocs 0 à k−1 et prédit le bloc k. Le modèle n'est retenu que s'il bat la référence en moyenne et sur au moins 4 plis sur 5.
3. **Absence de fuite** : les caractéristiques de la partie t ne dépendent que des parties 0 à t−1. Un test le vérifie en modifiant toutes les parties à partir de t.
4. **Dérive** (dès 100 parties) : un test de Kolmogorov-Smirnov à deux échantillons compare ln M sur la première et la seconde moitié. Si p < 0,01, la distribution a changé et une alerte s'affiche.

Si une seule de ces conditions échoue, le verdict affiché est « Aucun modèle ne possède d'avantage prédictif démontré », et seule la loi du jeu est utilisée. Sur un générateur indépendant, c'est le résultat attendu. Les tests le confirment.

## Statut des valeurs et règles provisoires (v3.2)

Chaque valeur porte un statut, affiché dans la Fiche, le Labo, l'Analyse admin et le tableau de bord :

| Statut | Sens |
|---|---|
| OFFICIELLE | Confirmée par une source fiable : page de l'éditeur, ou fiche du jeu relevée par l'admin |
| CALCULÉE | Obtenue par une formule à partir de valeurs confirmées |
| ESTIMÉE | Estimée statistiquement sur des parties observées, avec intervalle de confiance |
| HYPOTHÈSE | Valeur provisoire choisie pour faire fonctionner le moteur |
| INCONNUE | Aucune information fiable |

Un résultat calculé prend le statut le plus faible de ses entrées : une probabilité calculée sur une règle en HYPOTHÈSE reste une HYPOTHÈSE.

### Règles provisoires (`lib/casino_math/hypotheses.dart`)

Méthode : on garde tout ce qui est officiel, on choisit la structure la plus simple compatible avec les règles connues, et on CALCULE les multiplicateurs manquants par la formule du RTP constant, M = ⌊100·RTP / P⌋ / 100 (arrondi au centième inférieur, comme les jeux l'affichent).

| Jeu | Hypothèse | Statut |
|---|---|---|
| Apple of Fortune | 10 rangées de 5 cases, 1 perdante par rangée | HYPOTHÈSE |
| Towers | 8 lignes de 4 cases, 1 dangereuse (niveau le plus simple sur 5) | HYPOTHÈSE |
| Double, Colors | roue de 15 cases : 7 rouges ×2, 7 noires ×2, 1 verte ×14 | HYPOTHÈSE |
| Thimbles | 3 gobelets | HYPOTHÈSE |
| King Thimbles | 3 gobelets : sources secondaires RTP 95 % et maximum ×2,85, or 0,95 × 3 = 2,85 | ESTIMÉE |
| Penalty Duel | multiplicateurs officiels, p = RTP / m (même RTP pour chaque pari) | HYPOTHÈSE |
| Penalty, Go Goal, Punch It | tirs successifs, 1 chance sur 2 par tir, k buts de suite | HYPOTHÈSE |
| Mines (hors Turbo Mines) | grille 5 × 5 ; le nombre de mines est choisi par le joueur | HYPOTHÈSE |
| Turbo Mines | grille 5 × 5 parmi les grilles officielles | OFFICIELLE |
| Crash, Dice, Coinflip (mécanique confirmée) | loi déduite de la règle et du RTP | CALCULÉE |
| Crash dont la mécanique est déduite du nom | loi Crash standard | HYPOTHÈSE |

Les hypothèses se remplacent dans Réglages : on recopie la règle du jeu et on règle le « Statut des règles ». Le bouton « Remettre les règles provisoires de N23 » les rétablit.

**Membres** : depuis la v3.2, la cote calculée à partir des règles provisoires (grille, roue, paris, gobelets) est proposée aux membres par défaut. L'admin peut la retirer jeu par jeu en décochant « Proposer la cote aux membres même si les règles sont une HYPOTHÈSE » dans Réglages. Le statut HYPOTHÈSE reste affiché dans la vue admin. Les écrans Casino affichent aussi que les pronostics sont réservés aux joueurs qui ont créé leur compte bookmaker avec le code promo N23.

### RTP ESTIMÉ (Crash)

Sous P(M ≥ x) = RTP / x, on a RTP = x·P(M ≥ x) pour tout x. L'estimateur prend x0 = 1,2 : le seuil est bas, donc la variance est faible, et il reste loin de l'arrondi à ×1,00. On l'utilise avec l'intervalle de Wilson à 95 %, multiplié par 1,2, et seulement à partir de 200 parties.

Tests :
- à 96 % sur 100 000 parties, l'estimation tombe à ±0,5 point ;
- la couverture réelle de l'intervalle, mesurée sur 200 répétitions, dépasse 90 %.

### Modèles Provably Fair génériques

Aucun éditeur consulté ne publie sa formule « empreinte → multiplicateur ». Le vérificateur propose donc des modèles génériques, au statut HYPOTHÈSE, tous de la forme standard des Crash :

U = 52 premiers bits de l'empreinte / 2^52, M = max(1 ; ⌊100·RTP / (1 − U)⌋ / 100).

Les variantes ne diffèrent que par l'empreinte utilisée :
- A : empreinte combinée affichée ;
- B : SHA-512 de la graine serveur et des graines client ;
- C : HMAC-SHA256 ;
- D : SHA-256 de la graine serveur.

Cette forme donne exactement P(M ≥ x) = RTP / x, ce qu'un test sur 1 000 000 de tirages vérifie. Pour une partie TERMINÉE, chaque modèle est comparé au multiplicateur affiché. Un modèle qui coïncide sur plusieurs parties est compatible avec le jeu ; un seul accord ne prouve rien. Rien de tout cela ne permet de connaître une partie à venir : la graine serveur reste secrète tant que la partie n'est pas jouée.

### Validation et historique

`lib/services/casino_validation.dart` classe les problèmes en trois niveaux :
- **erreur** : bloque l'enregistrement ;
- **avertissement** : RTP implicite supérieur à 100 %, multiplicateurs décroissants, cibles au-delà du maximum ;
- **information** : valeur non confirmée.

Chaque enregistrement de réglages écrit dans `casino_games/{clé}/history` qui l'a fait, quand, et les valeurs avant et après.

## Versionnement

`casinoEngineVersion` (actuellement 3.2.0) est enregistré avec chaque analyse (`engineVersion`). On sait ainsi quelle version a produit chaque résultat.

## Méthodes écartées

**XGBoost, Random Forest et LightGBM** ne sont pas utilisés (pas de bibliothèque Dart fiable, et surtout aucun signal à apprendre). Sur un générateur indépendant, aucune variable ne porte d'information : ces modèles très flexibles ne feraient qu'apprendre le bruit, c'est-à-dire du surapprentissage. La régression logistique pénalisée suffit pour tester s'il existe un signal. Si un jour elle en trouvait un, et qu'il était confirmé sur de nouvelles données, un modèle plus riche pourrait être envisagé.

**La loi de Poisson** n'est pas utilisée : ces jeux ne comptent pas d'événements par intervalle.

## Performance réelle

L'écran admin « Analyses et performances » reprend chaque analyse Crash enregistrée. Il la compare aux 20 parties ajoutées après elle :

- probabilité annoncée contre fréquence réelle, avec son intervalle ;
- Brier, comparé à p(1 − p), le Brier attendu d'une probabilité p bien calibrée.

## Tests

`flutter test test/casino_math_test.dart` vérifie trois choses :

- **les valeurs de référence** : Φ(1,96), Wilson 5/10, test binomial 7/10, quantiles du χ² des tables, Brier et Log Loss ;
- **le comportement attendu sur une suite simulée selon la loi du jeu** : fréquences conformes, indépendance, modèle qui ne bat pas la référence, Monte-Carlo égal à l'espérance exacte ;
- **la détection** : une suite réellement dépendante, où le modèle doit battre la référence, et des distributions ou placements truqués, qui doivent être détectés.

`test/casino_lab_test.dart` (27 tests) vérifie :

- les simulations contre la théorie : fréquences, χ², espérance, écart-type, médiane, reproductibilité, plafond ;
- la performance : 1 000 000 de simulations en moins de 5 s ;
- Mines contre C(N − m, k) / C(N, k) ;
- les stratégies sur des suites connues (gain, drawdown, ruine, stop-loss) et en simulation, contre R·s·(r − 1) ;
- les anomalies : données conformes sans alerte, puis double import, valeurs invalides et collecte sélective détectés ;
- les vecteurs officiels SHA-256 et SHA-512 de « abc ».

`test/casino_engines_test.dart` (68 tests) vérifie :

- les moteurs Dice, Coinflip, Thimbles et Double, ainsi que les entrées invalides (aucune division par zéro) ;
- la cohérence du catalogue : toute valeur vérifiée a une source et une date ;
- les réglages par défaut, et la lecture d'un document nul, vide ou invalide ;
- l'absence de fuite de données, la validation croisée (suite indépendante rejetée, suite dépendante détectée) et le test KS ;
- 1 000 000 de simulations pour Dice, Thimbles et Mines, avec une graine reproductible ;
- les filtres du tableau de bord, et l'affichage des fiches, des résultats et du tableau de bord.

`test/casino_layout_test.dart` vérifie que l'affichage ne déborde pas à 320, 411 et 800 px, avec une police normale ou agrandie.

## Limites

- Aucun gain n'est garanti. Les probabilités décrivent le jeu ; elles ne permettent pas de connaître la prochaine partie.
- La qualité des contrôles dépend de la quantité et de l'exactitude des parties saisies.
- Le RTP utilisé est celui que l'admin renseigne : il doit venir de la documentation officielle du jeu.
- Le moteur ne place aucune mise et n'accède à aucune plateforme.
- Penalty, Penalty Duel, Go Goal et Punch It n'ont pas de moteur : voir `docs/casino-audit.md`.
