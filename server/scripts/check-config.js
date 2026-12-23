// Vérifie la configuration SasPay sans rien payer : `npm run check-config`
// (avec les variables d'environnement chargées, ex. `node --env-file=.env scripts/check-config.js`).
import { saspay } from '../lib/saspay.js';

const missing = ['SASPAY_API_KEY', 'SASPAY_API_BASE', 'SASPAY_WEBHOOK_SECRET', 'APP_URL', 'FIREBASE_SERVICE_ACCOUNT'].filter(
  (name) => !process.env[name],
);
if (missing.length) console.log('Variables manquantes :', missing.join(', '));

const key = process.env.SASPAY_API_KEY ?? '';
const base = process.env.SASPAY_API_BASE ?? '';
if (key.startsWith('sk_test_') && !base.includes('sandbox')) console.log('Attention : clé de test avec l’API de production.');
if (key.startsWith('sk_live_') && base.includes('sandbox')) console.log('Attention : clé de production avec l’API sandbox.');

try {
  const rates = await saspay.myRates();
  console.log('Clé SasPay valide. Réseaux disponibles :', JSON.stringify(rates).slice(0, 600));
} catch (error) {
  console.log('Échec SasPay :', error.status, error.code ?? '', error.message);
  process.exitCode = 1;
}
