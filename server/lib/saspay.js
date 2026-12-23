import { createHmac, timingSafeEqual } from 'node:crypto';

// Client minimal de l'API SasPay (https://docs.saspay.me/api-reference/openapi.json).
// La clé ne quitte jamais le serveur et n'est jamais journalisée.

export class SasPayError extends Error {
  constructor(status, code, message) {
    super(message || code || `SasPay HTTP ${status}`);
    this.status = status;
    this.code = code;
  }
}

function base() {
  return (process.env.SASPAY_API_BASE || 'https://sandbox-api.saspay.me/api/v1').replace(/\/+$/, '');
}

async function call(method, path, { body, idempotencyKey } = {}) {
  const key = process.env.SASPAY_API_KEY;
  if (!key) throw new SasPayError(0, 'config', 'SASPAY_API_KEY manquant');
  const headers = { Authorization: `Bearer ${key}`, Accept: 'application/json' };
  if (body) headers['Content-Type'] = 'application/json';
  if (idempotencyKey) headers['Idempotency-Key'] = idempotencyKey;

  const response = await fetch(base() + path, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  let payload = null;
  try {
    payload = await response.json();
  } catch {
    // corps vide ou non JSON
  }
  if (!response.ok || payload?.success === false) {
    const err = payload?.error ?? {};
    throw new SasPayError(response.status, err.code, err.message || JSON.stringify(payload ?? {}).slice(0, 300));
  }
  // Réponses enveloppées {success, data} ou directes.
  return payload?.data ?? payload ?? {};
}

export const saspay = {
  /** Page de paiement hébergée (le client choisit son réseau). */
  createCheckoutSession: (body) => call('POST', '/checkout-sessions/', { body }),
  /** Statut de la session + transaction associée (re-vérifie la passerelle). */
  checkoutStatus: (id) => call('GET', `/checkout-sessions/${encodeURIComponent(id)}/status/`),
  /** Statut réel d'un paiement. Seul SUCCESS autorise la livraison. */
  verifyPayment: (id) => call('GET', `/payments/${encodeURIComponent(id)}/verify/`),
  /** Retrait vers mobile money. Toujours avec une Idempotency-Key stable. */
  initializePayout: (body, idempotencyKey) => call('POST', '/payouts/initialize/', { body, idempotencyKey }),
  verifyPayout: (id) => call('GET', `/payouts/${encodeURIComponent(id)}/verify/`),
  /** Configuration : réseaux et tarifs du compte. */
  myRates: () => call('GET', '/pricing/my-rates/'),
};

/**
 * Signature d'un webhook SasPay : HMAC SHA-256 (hex) de `${timestamp}.${corps brut}`,
 * horodatage à moins de 5 minutes.
 */
export function webhookIsValid(rawBody, signature, timestamp, secret, nowSeconds = Date.now() / 1000) {
  if (!rawBody || !signature || !timestamp || !secret) return false;
  const ts = Number(timestamp);
  if (!Number.isFinite(ts) || Math.abs(nowSeconds - ts) > 300) return false;
  const expected = createHmac('sha256', secret).update(`${timestamp}.`).update(rawBody).digest('hex');
  const a = Buffer.from(expected);
  const b = Buffer.from(String(signature).toLowerCase());
  return a.length === b.length && timingSafeEqual(a, b);
}
