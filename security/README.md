# Outil de sécurité N23 Pronos

Trois contrôles, à relancer avant chaque mise en ligne :

| Commande | Ce qu'elle fait | Touche aux vraies données ? |
|---|---|---|
| `npm run secrets` | cherche des clés secrètes (SasPay, OpenAI, compte de service Firebase…) dans le code, la PWA compilée et l'APK | non |
| `npm run rules` | lance une base Firestore de test sur ce PC et attaque les règles `../firestore.rules` avec de faux utilisateurs (75 scénarios : se faire admin, prolonger son VIP, se créditer, valider sa propre preuve…) | non (émulateur local) |
| `npm run live` | joue un visiteur malveillant contre le serveur, la PWA et Firestore en ligne, en lecture seule | non (aucune écriture acceptée) |
| `npm run all` | les trois à la suite | non |

Prérequis : Node 20+, et Java 21+ pour `npm run rules`
(celui d'Android Studio convient : `export PATH="/c/Program Files/Android/Android Studio/jbr/bin:$PATH"`).

Comparer avec d'autres règles (ex. celles publiées) : `N23_RULES=chemin/vers/regles.txt npm run rules`.
