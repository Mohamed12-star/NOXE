import { db, FieldValue } from '../lib/firebase.js';
import { HttpError, json, readJson, requireUser, preflight, route } from '../lib/http.js';
import { CURRENCY, PLANS, toDecimal } from '../lib/rules.js';
import { saspay } from '../lib/saspay.js';

// POST /api/checkout  { planId: "week" | "month" }
// Crée une page de paiement SasPay et renvoie son adresse à ouvrir.
export const POST = route(async (request) => {
  const user = await requireUser(request);
  const { planId } = await readJson(request);
  const plan = PLANS[planId];
  if (!plan) throw new HttpError(400, 'Formule inconnue.');

  const profile = await db.collection('users').doc(user.uid).get();
  const name = profile.get('displayName') || user.name || (user.email ?? '').split('@')[0] || 'Client N23';
  if (!user.email) throw new HttpError(400, 'Votre compte doit avoir une adresse e-mail pour payer.');

  const appUrl = (process.env.APP_URL ?? '').replace(/\/+$/, '');
  const session = await saspay.createCheckoutSession({
    amount: toDecimal(plan.amount),
    currency: CURRENCY,
    description: `N23 Pronos - ${plan.title} (${plan.days} jours)`,
    customer_email: user.email,
    customer_name: name,
    return_url: appUrl ? `${appUrl}/api/return` : undefined,
    metadata: { uid: user.uid, planId: plan.id },
  });
  if (!session.id || !session.checkout_url) throw new HttpError(502, 'SasPay n’a pas renvoyé de page de paiement.');

  await db.collection('orders').doc(session.id).set({
    uid: user.uid,
    email: user.email,
    planId: plan.id,
    days: plan.days,
    amount: plan.amount,
    currency: CURRENCY,
    status: 'pending',
    checkoutUrl: session.checkout_url,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  return json({ sessionId: session.id, checkoutUrl: session.checkout_url });
});

export const OPTIONS = preflight;
