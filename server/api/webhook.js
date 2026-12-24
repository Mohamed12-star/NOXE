import { waitUntil } from '@vercel/functions';

import { json } from '../lib/http.js';
import { reconcilePendingOrders } from '../lib/orders.js';
import { webhookIsValid } from '../lib/saspay.js';

const PAYMENT_EVENTS = ['transaction.success', 'transaction.failed'];

// GET /api/webhook : SasPay vérifie que l'adresse répond.
export function GET() {
  return json({ ok: true });
}

export function HEAD() {
  return new Response(null, { status: 200 });
}

// POST /api/webhook  (appelé par SasPay)
// La notification ne contient pas l'identifiant de la session de checkout :
// on rapproche donc les commandes en attente, chacune vérifiée auprès de SasPay.
// La notification ne sert que de « réveil » : rien n'est livré sur sa seule foi.
export async function POST(request) {
  const raw = await request.text(); // corps brut : obligatoire pour la signature
  const valid = webhookIsValid(
    raw,
    request.headers.get('x-webhook-signature'),
    request.headers.get('x-webhook-timestamp'),
    process.env.SASPAY_WEBHOOK_SECRET,
  );
  const event = request.headers.get('x-webhook-event') ?? safeEvent(raw);
  if (!valid) {
    // Les événements de paiement doivent être signés. Un test de SasPay
    // (vérification de l'adresse, webhook.test) reçoit 200 sans rien déclencher.
    if (PAYMENT_EVENTS.includes(event)) return json({ error: 'signature invalide' }, 401);
    return json({ received: true, verified: false });
  }

  if (PAYMENT_EVENTS.includes(event)) {
    // Réponse immédiate à SasPay, traitement en tâche de fond.
    waitUntil(reconcilePendingOrders().catch((e) => console.error('webhook', e.message)));
  }
  return json({ received: true });
}

function safeEvent(raw) {
  try {
    return JSON.parse(raw).event;
  } catch {
    return null;
  }
}
