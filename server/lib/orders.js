import { randomInt } from 'node:crypto';

import { db, FieldValue, Timestamp } from './firebase.js';
import { CURRENCY, PLANS, randomCode } from './rules.js';
import { saspay } from './saspay.js';

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * Fait le point sur une commande (= une session de checkout SasPay).
 *
 * Interroge SasPay, et si le paiement est réellement SUCCESS :
 *  - active le VIP (une clé `activation_keys` déjà liée au compte, comme
 *    celles saisies à la main : l'app la retrouve toute seule) ;
 *  - au 1er achat d'un filleul, crédite la commission de son parrain.
 * Le tout une seule fois, dans une transaction Firestore.
 *
 * Renvoie le statut de la commande : pending | paid | failed | expired.
 */
export async function reconcileOrder(sessionId) {
  const orderRef = db.collection('orders').doc(sessionId);
  const order = await orderRef.get();
  if (!order.exists) return 'unknown';
  if (order.get('status') !== 'pending') return order.get('status');

  const session = await saspay.checkoutStatus(sessionId);
  const sessionStatus = String(session.status ?? '').toUpperCase();
  const transactionId = session.transaction_id;

  if (sessionStatus === 'EXPIRED' || sessionStatus === 'CANCELLED') {
    await orderRef.update({ status: 'expired', updatedAt: FieldValue.serverTimestamp() });
    return 'expired';
  }
  if (!transactionId) return 'pending';

  // La session ne suffit pas : on vérifie le paiement lui-même.
  const payment = await saspay.verifyPayment(transactionId);
  const paymentStatus = String(payment.status ?? '').toUpperCase();
  if (paymentStatus === 'FAILED' || paymentStatus === 'CANCELLED') {
    // La page de checkout permet de réessayer : on ne clôt pas la commande
    // tant que la session n'a pas expiré.
    await orderRef.update({ lastPaymentStatus: paymentStatus, updatedAt: FieldValue.serverTimestamp() });
    return 'pending';
  }
  if (paymentStatus !== 'SUCCESS') return 'pending';

  const plan = PLANS[order.get('planId')];
  const paid = Number(payment.requested_amount ?? payment.amount);
  if (!plan || payment.currency !== CURRENCY || !(paid >= plan.amount)) {
    await orderRef.update({
      status: 'review',
      reviewReason: `Montant ou devise inattendus : ${payment.requested_amount} ${payment.currency}`,
      transactionId,
      updatedAt: FieldValue.serverTimestamp(),
    });
    console.error('Commande à vérifier', sessionId);
    return 'review';
  }

  return deliver(orderRef, plan, transactionId, payment.net_amount ?? null);
}

async function deliver(orderRef, plan, transactionId, netAmount) {
  return db.runTransaction(async (tx) => {
    // --- lectures ---
    const order = await tx.get(orderRef);
    if (order.get('status') !== 'pending') return order.get('status');
    const uid = order.get('uid');
    const userRef = db.collection('users').doc(uid);
    const [user, keys] = await Promise.all([
      tx.get(userRef),
      tx.get(db.collection('activation_keys').where('uid', '==', uid)),
    ]);

    let referrerRef = null;
    let referrer = null;
    const referredBy = user.get('referredBy');
    if (referredBy && !user.get('referralRewardedAt')) {
      referrerRef = db.collection('affiliates').doc(referredBy);
      referrer = await tx.get(referrerRef);
    }

    // --- VIP : les jours s'ajoutent après un abonnement en cours ---
    let base = Date.now();
    for (const k of keys.docs) {
      const end = k.get('expiresAt');
      if (end instanceof Timestamp && end.toMillis() > base) base = end.toMillis();
    }
    const expiresAt = Timestamp.fromMillis(base + plan.days * DAY_MS);
    const keyRef = db.collection('activation_keys').doc(randomCode(12, randomInt));

    // --- écritures ---
    tx.create(keyRef, {
      days: plan.days,
      used: true,
      uid,
      email: order.get('email') ?? '',
      usedAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(),
      expiresAt,
      source: 'saspay',
      orderId: orderRef.id,
    });
    tx.update(orderRef, {
      status: 'paid',
      paidAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      transactionId,
      netAmount,
      keyId: keyRef.id,
      expiresAt,
    });
    const userUpdate = { hasPaid: true, lastPaidAt: FieldValue.serverTimestamp() };

    if (referrer?.exists) {
      tx.update(referrerRef, {
        balance: FieldValue.increment(plan.commission),
        totalEarned: FieldValue.increment(plan.commission),
        paidReferrals: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      });
      tx.create(db.collection('wallet_transactions').doc(`commission_${uid}`), {
        uid: referredBy,
        type: 'commission',
        amount: plan.commission,
        label: `Commission : filleul abonné ${plan.title}`,
        fromName: firstName(user.get('displayName') ?? order.get('email')),
        refId: orderRef.id,
        createdAt: FieldValue.serverTimestamp(),
      });
      userUpdate.referralRewardedAt = FieldValue.serverTimestamp();
    }
    tx.set(userRef, userUpdate, { merge: true });
    return 'paid';
  });
}

/** Commandes encore en attente (récentes) : utilisé par le webhook. */
export async function reconcilePendingOrders(maxAgeHours = 48) {
  const pending = await db.collection('orders').where('status', '==', 'pending').limit(50).get();
  const limit = Date.now() - maxAgeHours * 60 * 60 * 1000;
  const results = {};
  for (const doc of pending.docs) {
    const created = doc.get('createdAt');
    if (created instanceof Timestamp && created.toMillis() < limit) continue;
    try {
      results[doc.id] = await reconcileOrder(doc.id);
    } catch (error) {
      console.error('Rapprochement impossible', doc.id, error.message);
    }
  }
  return results;
}

/** "Awa Sossou" -> "Awa", "awa@mail.com" -> "awa" : pas de nom complet chez le parrain. */
function firstName(value) {
  const text = String(value ?? '').trim();
  if (!text) return 'Un filleul';
  return text.split('@')[0].split(/\s+/)[0].slice(0, 20);
}
