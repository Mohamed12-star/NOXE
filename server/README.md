# Serveur N23 Pronos (Vercel)

Gère les paiements VIP SasPay, le parrainage, le portefeuille et les retraits.
La clé SasPay est uniquement ici, jamais dans l'APK.

## Règles

| | Formule semaine | Formule mois |
|---|---|---|
| Prix | 1 500 FCFA | 5 000 FCFA |
| Gain du parrain (1er achat du filleul, une seule fois) | 500 FCFA | 1 000 FCFA |

Retrait minimum : 2 000 FCFA, validé par l'admin. Tout est dans `lib/rules.js`.

## Routes

| Route | Qui | Rôle |
|---|---|---|
| `POST /api/checkout` | utilisateur | crée la page de paiement SasPay |
| `POST /api/order-status` | utilisateur | vérifie le paiement et active le VIP |
| `POST /api/webhook` | SasPay | notification de paiement (signature vérifiée) |
| `GET /api/return` | navigateur | page « Paiement reçu » |
| `POST /api/affiliate/me` | utilisateur | crée le code de parrainage |
| `POST /api/affiliate/apply` | utilisateur | saisit le code de son parrain |
| `POST /api/affiliate/withdraw` | utilisateur | demande un retrait |
| `POST /api/admin/withdrawal` | admin | envoyer / vérifier / marquer payé / refuser |

## Mise en ligne (une seule fois)

1. **Compte de service Firebase** : Console Firebase > projet `noxe-pronos` >
   Paramètres > Comptes de service > « Générer une nouvelle clé privée ».
   Garde le fichier JSON en lieu sûr, ne le mets pas dans Git.
2. **Vercel** : New Project > importer le dépôt GitHub `NOXE` >
   *Root Directory* = `server`. Ajouter les variables de `.env.example`
   (`FIREBASE_SERVICE_ACCOUNT` = contenu du fichier JSON).
3. Après le déploiement, mettre l'adresse Vercel dans `APP_URL` (Vercel) et dans
   `kServerUrl` (`lib/services/api_client.dart`), puis redéployer.
4. **SasPay** (app.saspay.me > Développeur) :
   - clé API avec le droit `BOTH` (encaissement + retraits) ;
   - webhook vers `https://<adresse-vercel>/api/webhook`, événements
     `transaction.success` et `transaction.failed` ; copier le `signing_secret`
     dans `SASPAY_WEBHOOK_SECRET`.
5. **Règles Firestore** : copier `../firestore.rules` dans Console Firebase >
   Firestore > Règles > Publier.
6. Vérifier : `node --env-file=.env scripts/check-config.js` (avec un fichier
   `.env` local, jamais commité).

## Retraits et adresse IP

SasPay n'accepte les retraits par API que depuis une IP enregistrée, et Vercel
(gratuit) n'a pas d'IP fixe. Si « Envoyer via SasPay » répond
`ip_not_whitelisted`, payer depuis le tableau de bord SasPay puis toucher
« Marquer payé » dans l'app : le portefeuille du parrain est mis à jour pareil.

## Tests

`npm test` : règles (montants, retraits, numéros, codes) et signature des
webhooks. Non vérifié à ce jour : un vrai paiement et un vrai retrait en
sandbox SasPay (nécessite la clé `sk_test_` et le déploiement).
