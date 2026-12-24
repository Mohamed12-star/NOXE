import { db } from '../lib/firebase.js';
import { HttpError, json, readJson, requireUser, preflight, route } from '../lib/http.js';
import { reconcileOrder } from '../lib/orders.js';

// POST /api/order-status  { sessionId }
// Appelé par l'app au retour du paiement : active le VIP si SasPay confirme.
export const POST = route(async (request) => {
  const user = await requireUser(request);
  const { sessionId } = await readJson(request);
  if (typeof sessionId !== 'string' || !sessionId) throw new HttpError(400, 'Commande inconnue.');

  const order = await db.collection('orders').doc(sessionId).get();
  if (!order.exists || order.get('uid') !== user.uid) throw new HttpError(404, 'Commande introuvable.');

  const status = await reconcileOrder(sessionId);
  return json({ status });
});

export const OPTIONS = preflight;
