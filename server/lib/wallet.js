import { randomInt } from 'node:crypto';

import { db, FieldValue } from './firebase.js';
import { HttpError } from './http.js';
import {
  CURRENCY,
  normalizeMsisdn,
  normalizeReferralCode,
  PAYOUT_COUNTRIES,
  randomCode,
  toDecimal,
  validateWithdrawal,
} from './rules.js';
import { SasPayError, saspay } from './saspay.js';

const affiliates = db.collection('affiliates');
const codes = db.collection('referral_codes');
const withdrawals = db.collection('withdrawals');
const ledger = db.collection('wallet_transactions');

/** Crée le portefeuille et le code de parrainage d'un utilisateur, s'il n'en a pas. */
export async function ensureAffiliate(user) {
  const ref = affiliates.doc(user.uid);
  const existing = await ref.get();
  if (existing.exists) return existing.data();

  for (let attempt = 0; attempt < 8; attempt++) {
    const code = randomCode(6, randomInt);
    try {
      return await db.runTransaction(async (tx) => {
        const [mine, taken] = await Promise.all([tx.get(ref), tx.get(codes.doc(code))]);
        if (mine.exists) return mine.data();
        if (taken.exists) throw new CodeTaken();
        const data = {
          uid: user.uid,
          code,
          balance: 0,
          held: 0,
          totalEarned: 0,
          totalWithdrawn: 0,
          referredCount: 0,
          paidReferrals: 0,
          createdAt: FieldValue.serverTimestamp(),
        };
        tx.create(codes.doc(code), { uid: user.uid, createdAt: FieldValue.serverTimestamp() });
        tx.create(ref, data);
        return { ...data, createdAt: null };
      });
    } catch (error) {
      if (!(error instanceof CodeTaken)) throw error;
    }
  }
  throw new HttpError(500, 'Impossible de créer le code. Réessayez.');
}

class CodeTaken extends Error {}

/** Le filleul saisit le code de son parrain (une seule fois, avant tout achat). */
export async function applyReferralCode(user, rawCode) {
  const code = normalizeReferralCode(rawCode);
  if (code.length !== 6) throw new HttpError(400, 'Code de parrainage invalide.');

  return db.runTransaction(async (tx) => {
    const userRef = db.collection('users').doc(user.uid);
    const [codeDoc, me] = await Promise.all([tx.get(codes.doc(code)), tx.get(userRef)]);
    if (!codeDoc.exists) throw new HttpError(404, 'Ce code de parrainage n’existe pas.');
    const referrerUid = codeDoc.get('uid');
    if (referrerUid === user.uid) throw new HttpError(400, 'Vous ne pouvez pas utiliser votre propre code.');
    if (me.get('referredBy')) throw new HttpError(409, 'Vous avez déjà un parrain.');
    if (me.get('hasPaid')) {
      throw new HttpError(409, 'Le code de parrainage doit être saisi avant votre premier abonnement.');
    }
    const referrerRef = affiliates.doc(referrerUid);
    const referrer = await tx.get(referrerRef);
    if (!referrer.exists) throw new HttpError(404, 'Ce code de parrainage n’existe pas.');

    tx.set(
      userRef,
      { referredBy: referrerUid, referredByCode: code, referredAt: FieldValue.serverTimestamp() },
      { merge: true },
    );
    tx.update(referrerRef, { referredCount: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp() });
    return { code };
  });
}

/** Demande de retrait : l'argent est mis de côté jusqu'à la décision de l'admin. */
export async function requestWithdrawal(user, body) {
  const country = String(body.country ?? '').toUpperCase();
  const request = {
    amount: Number(body.amount),
    country,
    method: String(body.method ?? ''),
    msisdn: normalizeMsisdn(body.msisdn, country),
    fullName: String(body.fullName ?? '').trim().slice(0, 80),
  };

  return db.runTransaction(async (tx) => {
    const ref = affiliates.doc(user.uid);
    const [wallet, mine] = await Promise.all([tx.get(ref), tx.get(withdrawals.where('uid', '==', user.uid))]);
    if (!wallet.exists) throw new HttpError(404, 'Portefeuille introuvable.');
    if (mine.docs.some((d) => ['pending', 'processing'].includes(d.get('status')))) {
      throw new HttpError(409, 'Vous avez déjà un retrait en cours. Attendez qu’il soit traité.');
    }
    const error = validateWithdrawal(request, wallet.get('balance') ?? 0);
    if (error) throw new HttpError(400, error);

    const withdrawalRef = withdrawals.doc();
    tx.update(ref, {
      balance: FieldValue.increment(-request.amount),
      held: FieldValue.increment(request.amount),
      updatedAt: FieldValue.serverTimestamp(),
    });
    tx.create(withdrawalRef, {
      ...request,
      uid: user.uid,
      email: user.email ?? '',
      currency: CURRENCY,
      methodLabel: PAYOUT_COUNTRIES[country].methods[request.method],
      status: 'pending',
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    tx.create(ledger.doc(`withdrawal_${withdrawalRef.id}`), {
      uid: user.uid,
      type: 'withdrawal',
      amount: -request.amount,
      label: `Retrait vers ${PAYOUT_COUNTRIES[country].methods[request.method]} ${request.msisdn}`,
      refId: withdrawalRef.id,
      createdAt: FieldValue.serverTimestamp(),
    });
    return { id: withdrawalRef.id };
  });
}

// ---------------------------------------------------------------- admin

/** Change l'état d'un retrait et met le portefeuille à jour, en une transaction. */
async function settle(id, from, to, extra = {}) {
  return db.runTransaction(async (tx) => {
    const ref = withdrawals.doc(id);
    const w = await tx.get(ref);
    if (!w.exists) throw new HttpError(404, 'Retrait introuvable.');
    if (!from.includes(w.get('status'))) {
      throw new HttpError(409, `Ce retrait est déjà « ${w.get('status')} ».`);
    }
    const amount = w.get('amount');
    const wallet = affiliates.doc(w.get('uid'));

    if (to === 'paid') {
      tx.update(wallet, {
        held: FieldValue.increment(-amount),
        totalWithdrawn: FieldValue.increment(amount),
        updatedAt: FieldValue.serverTimestamp(),
      });
    } else if (to === 'rejected' || to === 'failed') {
      // L'argent revient dans le solde du parrain.
      tx.update(wallet, {
        held: FieldValue.increment(-amount),
        balance: FieldValue.increment(amount),
        updatedAt: FieldValue.serverTimestamp(),
      });
      tx.create(ledger.doc(`refund_${id}`), {
        uid: w.get('uid'),
        type: 'refund',
        amount,
        label: to === 'rejected' ? 'Retrait refusé : montant restitué' : 'Retrait échoué : montant restitué',
        refId: id,
        createdAt: FieldValue.serverTimestamp(),
      });
    }
    tx.update(ref, { ...extra, status: to, updatedAt: FieldValue.serverTimestamp() });
    return { ...w.data(), ...extra, status: to };
  });
}

/** Valider : envoi automatique via SasPay. */
export async function approveWithdrawal(admin, id) {
  // On réserve le retrait avant d'appeler SasPay : impossible de l'envoyer deux fois.
  const w = await settle(id, ['pending'], 'processing', { approvedBy: admin.uid, lastError: null });
  try {
    const result = await saspay.initializePayout(
      payoutBody(w, id),
      `n23-withdrawal-${id}`,
    );
    await withdrawals.doc(id).update({ payoutId: result.id, updatedAt: FieldValue.serverTimestamp() });
    return { status: 'processing', payoutId: result.id };
  } catch (error) {
    // Rien n'est parti (ou SasPay a refusé) : le retrait redevient « en attente ».
    const message = describeSasPayError(error);
    const nothingSent =
      error instanceof SasPayError &&
      (error.code === 'config' || (error.status >= 400 && error.status < 500 && error.status !== 409));
    if (nothingSent) {
      await withdrawals.doc(id).update({ status: 'pending', lastError: message, updatedAt: FieldValue.serverTimestamp() });
      throw new HttpError(422, message);
    }
    // Erreur réseau ou 5xx : on ne sait pas si l'argent est parti. On garde « processing »
    // et l'admin relance la vérification (même Idempotency-Key, donc aucun double envoi).
    await withdrawals.doc(id).update({ lastError: message, updatedAt: FieldValue.serverTimestamp() });
    throw new HttpError(502, `${message} Touchez « Vérifier » dans un instant.`);
  }
}

/** Vérifier un retrait en cours auprès de SasPay. */
export async function refreshWithdrawal(id) {
  const snap = await withdrawals.doc(id).get();
  if (!snap.exists) throw new HttpError(404, 'Retrait introuvable.');
  if (snap.get('status') !== 'processing') return { status: snap.get('status') };

  let payoutId = snap.get('payoutId');
  if (!payoutId) {
    // Réponse perdue au 1er envoi : la même clé d'idempotence renvoie le retrait d'origine.
    const w = snap.data();
    try {
      const result = await saspay.initializePayout(
        payoutBody(w, id),
        `n23-withdrawal-${id}`,
      );
      payoutId = result.id;
      await withdrawals.doc(id).update({ payoutId, lastError: null, updatedAt: FieldValue.serverTimestamp() });
    } catch (error) {
      throw new HttpError(502, describeSasPayError(error));
    }
  }

  const payout = await saspay.verifyPayout(payoutId);
  const status = String(payout.status ?? '').toUpperCase();
  if (status === 'SUCCESS') return settle(id, ['processing'], 'paid', { paidAt: FieldValue.serverTimestamp(), payoutReference: payout.reference ?? null });
  if (status === 'FAILED' || status === 'CANCELLED') {
    return settle(id, ['processing'], 'failed', { lastError: `SasPay : retrait ${status}` });
  }
  return { status: 'processing' };
}

/** Payé à la main (depuis le tableau de bord SasPay ou autre). */
export function markWithdrawalPaid(admin, id, note) {
  return settle(id, ['pending'], 'paid', {
    paidAt: FieldValue.serverTimestamp(),
    paidManually: true,
    approvedBy: admin.uid,
    adminNote: String(note ?? '').slice(0, 200),
  });
}

export function rejectWithdrawal(admin, id, reason) {
  return settle(id, ['pending'], 'rejected', {
    rejectedBy: admin.uid,
    adminNote: String(reason ?? '').slice(0, 200) || 'Refusé par l’administrateur',
  });
}

function payoutBody(w, id) {
  return {
    amount: toDecimal(w.amount),
    currency: w.currency,
    country: w.country,
    method: w.method,
    recipient: { msisdn: w.msisdn },
    customer: {
      email: w.email || undefined,
      first_name: w.fullName,
      phone: `+${PAYOUT_COUNTRIES[w.country].dial}${w.msisdn}`,
    },
    description: 'Retrait gains parrainage N23',
    metadata: { withdrawalId: id, uid: w.uid },
  };
}

function describeSasPayError(error) {
  if (!(error instanceof SasPayError)) return 'SasPay injoignable.';
  switch (error.code) {
    case 'config':
      return 'Clé SasPay pas encore configurée : payez ce retrait à la main puis touchez « Marquer payé ».';
    case 'ip_not_whitelisted':
      return 'SasPay refuse : l’adresse IP du serveur n’est pas autorisée. Payez ce retrait à la main depuis SasPay puis touchez « Marquer payé ».';
    case 'insufficient_balance':
      return 'Solde SasPay insuffisant pour ce retrait.';
    case 'payout_not_enabled':
      return 'Les retraits ne sont pas activés sur votre compte SasPay.';
    case 'api_key_scope_forbidden':
      return 'La clé API SasPay n’a pas le droit de faire des retraits (scope PAYOUT ou BOTH requis).';
    case 'invalid_method':
    case 'no_route_available':
      return 'Réseau mobile money indisponible pour ce retrait.';
    case 'currency_country_mismatch':
      return 'Devise incompatible avec le pays du bénéficiaire.';
    default:
      return `SasPay : ${error.message}`;
  }
}
