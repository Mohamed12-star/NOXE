# Audit des jeux du Casino N23

Date : 24/12/2026. Version des algorithmes : 3.2.0.

## Méthode et limite de l'audit

Chaque jeu de l'app (`assets/casino/games`) a une fiche dans `lib/casino_math/game_catalog.dart`. Une valeur n'y est marquée « vérifiée » que si elle a été lue sur la page officielle de l'éditeur, avec son adresse et sa date. Toute autre valeur apparaît comme « Non vérifié ».

Ces valeurs sont celles de l'éditeur. Un bookmaker peut distribuer une version réglée autrement. Le RTP utilisé par N23 est donc réglable pour chaque bookmaker et chaque jeu, avec son origine :

- « Relevé dans le jeu (admin) » ;
- « Page officielle de l'éditeur » ;
- « Hypothèse de départ (97 %) ».

Sources lues mais inutilisables :

- La page de Spribe (Aviator) est rendue en JavaScript, et ses sous-domaines d'aide ne répondent pas.
- mascot.games refuse la lecture automatique.
- Les pages de SmartSoft (JetX) et d'Aviatrix n'indiquent pas de RTP.
- Les chiffres des sites d'avis (dev.to, sigma.world, slotcatalog…) sont des sources secondaires. Ils ne sont pas repris comme vérifiés.

## Valeurs officielles vérifiées (24/12/2026)

| Jeu | Éditeur | RTP | Maximum | Source |
|---|---|---|---|---|
| Spaceman | Pragmatic Play | 95 % | Non indiqué | [pragmaticplay.com](https://www.pragmaticplay.com/en/games/spaceman/) |
| Crash X | Turbo Games | 96 % | ×999 999 | [turbogames.io](https://turbogames.io/games/crash-x/) |
| Towers | Turbo Games | 95 % | ×3 840,21 | [turbogames.io](https://turbogames.io/games/towers/) |
| Turbo Mines | Turbo Games | 95 % | ×805 001 | [turbogames.io](https://turbogames.io/games/turbomines/) |
| Penalty Duel | BGaming | 96,14 % | ×4 860 | [bgaming.com](https://www.bgaming.com/games/penalty-duel) |

Remarques :

- **Spaceman** : des sites d'avis annoncent 96,5 %, alors que la page officielle indique 95 %. N23 retient 95 %.
- **Penalty Duel** : l'éditeur publie les multiplicateurs (tireur ×2 à ×15, gardien ×1,2 à ×2,5), mais pas leurs probabilités. Le « RTP live 7 jours » de sa page est une mesure observée, pas le RTP théorique.
- **Crash X** : le jeu de N23 n'est identifié au Crash X de Turbo Games que par son nom et son visuel. C'est à confirmer dans la fiche « Règles » du jeu chez chaque bookmaker.

## Non vérifié

- **RTP** : Aviator, Aviatrix, JetX, Lucky Jet, Crash et les autres Crash, Apple of Fortune, les Mines autres que Turbo Mines, Dice, Magic Dice, Coinflip, Double, Colors, Thimbles, King Thimbles, Penalty, Go Goal, Punch It.
  - Les 95 % de King Thimbles (Pixmove) ne viennent que de sites secondaires : le site de l'éditeur ne répond pas.
  - Le 97 % souvent cité pour Aviator ne vient que de sources secondaires. L'une d'elles indique d'ailleurs que l'opérateur peut choisir 94, 96 ou 97 %.
- **Multiplicateur maximal** : tous les jeux sauf Crash X, Towers, Turbo Mines et Penalty Duel.
- **Éditeur** : lu sur la vignette ou le logo du jeu, sans page officielle (1win Games, Mascot Gaming, Funky Games, Pixmove, Barbara Bang, Spribe).
- **Mécanique supposée Crash d'après le nom et le visuel** : Crash 1917, Crasher, Crash Royale, Dragon's Crash, Rocketon, Top Eagle, Aero, Football X, Maestro, SpaceXY.

## Moteurs par jeu

| Mécanique | Jeux | Moteur | Actif par défaut |
|---|---|---|---|
| Crash | Aviator, Aviatrix, JetX, Lucky Jet, Spaceman, Crash, Crash X et 10 autres | Crash | Oui |
| Grille par rangées | Apple of Fortune, Towers | Grille | Oui, mais l'analyse attend les règles de chaque rangée saisies par l'admin |
| Mines | Mines, Mines 2, Mines BB, Mines Blast, Mines Plus, Turbo Mines, Gems Mines, Football Mines, Mi Mines | Mines | Oui (25 cases, 3 mines, à ajuster) |
| Dés | Dice, Magic Dice | Tirage unique (Dice) | Oui |
| Pile ou face | Coinflip | Tirage unique (Coinflip) | Oui |
| Roue de couleurs | Double, Colors | Tirage unique (Double) | Oui, mais attend la composition de la roue |
| Gobelets | Thimbles, King Thimbles | Tirage unique (Thimbles) | Oui (3 gobelets, à ajuster) |
| Paris du jeu | Penalty, Penalty Duel, Go Goal, Punch It | Paris personnalisés | Oui, mais attend la probabilité et le multiplicateur de chaque pari |

Les quatre moteurs à tirage unique sont indépendants : chacun a ses paris, sa formule et sa simulation. Ils sont décrits dans `docs/casino-math.md`.

## Apple of Fortune

Ce qu'on sait :

- La règle : des rangées de cases, dont certaines perdantes. On monte et on encaisse quand on veut.
- La loi : la survie à la rangée k vaut Π (1 − perdantes/cases).

Ce que l'admin doit saisir : le nombre de cases, de cases perdantes et le multiplicateur de chaque rangée, chez chaque bookmaker. Aucune valeur n'est inventée. Le moteur suppose que les cases perdantes sont placées au hasard ; il le vérifie par un χ², mais ne prétend jamais pouvoir découvrir les positions gagnantes.

## Problèmes détectés et corrigés en 3.0.0

1. Mines était désactivé par défaut. Il est désormais actif, avec des réglages modifiables.
2. Aucune fiche technique par jeu : chaque jeu a maintenant la sienne (onglet « Fiche »).
3. Le RTP par défaut ne disait pas d'où il venait. Son origine est maintenant enregistrée et affichée.
4. Le modèle prédictif n'était validé que sur un seul découpage des données. Il l'est maintenant aussi par une validation croisée chronologique en 5 plis, avec un test de dérive de la distribution (Kolmogorov-Smirnov).
5. Dice, Coinflip, Double et Thimbles n'avaient pas de moteur.
6. Il n'existait pas de tableau de bord de tous les jeux.
7. Une ligne du tableau de bord débordait à 320 px avec une police agrandie. Le test d'affichage l'a détecté et elle a été corrigée.

## Ajouts de la version 3.1.0

- Un moteur « paris personnalisés » pour les jeux dont l'éditeur ne publie pas les probabilités. L'admin recopie chaque pari (« nom probabilité% multiplicateur ») et le RTP de chaque pari est calculé.
- Penalty Duel : RTP et maximum officiels, et un pré-remplissage proposé à l'admin. Il calcule p = RTP / m à partir des multiplicateurs officiels, sous une hypothèse affichée en orange. Il n'est jamais appliqué sans action de l'admin.

## Ajouts de la version 3.2.0

Tous les jeux ont désormais un moteur qui fonctionne. Quand une donnée officielle manque, une règle provisoire au statut HYPOTHÈSE, CALCULÉE ou ESTIMÉE la remplace. Le détail est dans `docs/casino-math.md`, section « Statut des valeurs ». Les modèles Provably Fair génériques et le RTP estimé sur l'historique sont décrits au même endroit.

## Ajouts de la version 3.3.0 (recherche du 24/12/2026)

Valeurs relevées sur des sites tiers (avis, agrégateurs), jamais chez l'éditeur : statut **ESTIMÉE**, avec leur source dans la fiche du jeu.

| Jeu | RTP | Maximum | Autres règles | Sources |
|---|---|---|---|---|
| Apple of Fortune | 99 % (calculé) | ×349,68 | ×1,23 · 1,54 · 1,93 · 2,41 · 4,02 · 6,71 · 11,18 · 27,97 · 69,93 · 349,68 ; pourries 1,1,1,1,2,2,2,3,3,4 sur 5 (calculées) | slotcatalog.com |
| Thimbles (1xGames) | 96 % (calculé) | ×2,88 | 1 balle ×2,88 (p = 1/3), 2 balles ×1,44 (p = 2/3) | deposit1xbetindia.com, qttar.com |
| Aviator | 97 % | — | un blog affirme un RTP réglable 94 / 96 / 97 % | tuttosport.com, sigma.world |
| Aviatrix | 97 % | ×10 000 | lcb.org : RTP non publié | vegasslotsonline.com, pokerlistings.com |
| JetX | 97 % | ×25 000 | pokerlistings.com donne ×10 000 | sigma.world, slotcatalog.com |
| Lucky Jet | 97 % | ×5 072 | | slotcatalog.com |
| Mines (1win) | 97 % | ×4 000 | RTP d'un site miroir non officiel | slotcatalog.com |
| Double (1win) | 95 % | — | Noir ×2, Rouge ×2, Blanc ×14 ; nombre de cases inconnu (7/7/1 donnerait 93,3 %) | slotcatalog.com |
| Penalty (1win) | 97 % | — | d'autres sites : 94 % ou 96 % ; échelle non trouvée | site 1win |
| Punch It | 96 % | ×388 | éditeur 100HP Gaming | slotcatalog.com |

Non trouvés : Mines Blast (Mascot), Gems Mines, Go Goal, Crash (1xGames, sources trop faibles), Crash 1917, Crasher, Crash Royale, Dragon's Crash, Rocketon, Top Eagle, Aero, Football X, Maestro, SpaceXY, Magic Dice, Colors.

## Ce qui ne peut pas être confirmé sans source officielle

- **Formule Provably Fair « empreinte → résultat »** : BGaming ([b2b.bgaming.com/provably-fair](https://b2b.bgaming.com/provably-fair)) et Turbo Games ([turbogames.io/provably-fair](https://turbogames.io/provably-fair/)) décrivent l'engagement SHA-256, que le vérificateur contrôle déjà. Ils ne publient pas la conversion de l'empreinte en résultat, et la page de Spribe n'est pas lisible. L'intégrer sans source reviendrait à l'inventer.
- **Données propres à chaque bookmaker**, visibles seulement dans le jeu : RTP réel, rangées d'Apple of Fortune et de Towers, roue de Double, nombre de gobelets, probabilités des paris de Penalty. N23 ne contourne aucune protection pour les obtenir.
- **XGBoost** : il ne sera utile que si la régression logistique et la validation croisée trouvent un jour un signal stable. Aucun n'existe sur ces générateurs.

## Fonctionnalités restantes

- Intégrer la formule officielle « empreinte → multiplicateur » d'un éditeur, une fois sa documentation obtenue.
- Relever dans chaque jeu, chez chaque bookmaker :
  - le RTP et le maximum affichés dans sa fiche « Règles » ;
  - les règles des rangées d'Apple of Fortune et de Towers ;
  - la roue de Double et de Colors ;
  - le nombre de gobelets de Thimbles.
- Recopier les probabilités des paris de Penalty, Go Goal et Punch It.
