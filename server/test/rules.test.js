import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { test } from 'node:test';

import { normalizeMsisdn, normalizeReferralCode, PLANS, randomCode, toDecimal, validateWithdrawal } from '../lib/rules.js';
import { webhookIsValid } from '../lib/saspay.js';

test('commissions fixées par formule', () => {
  assert.equal(PLANS.week.amount, 1500);
  assert.equal(PLANS.week.commission, 500);
  assert.equal(PLANS.month.amount, 5000);
  assert.equal(PLANS.month.commission, 1000);
});

test('montants en chaîne décimale', () => {
  assert.equal(toDecimal(1500), '1500.00');
  assert.throws(() => toDecimal(15.5));
  assert.throws(() => toDecimal(0));
});

test('validation des retraits', () => {
  const ok = { amount: 2000, country: 'BF', method: 'orange_bf', msisdn: '70123456', fullName: 'Awa Ouedraogo' };
  assert.equal(validateWithdrawal(ok, 2000), null);
  assert.match(validateWithdrawal({ ...ok, amount: 1999 }, 5000), /minimum/);
  assert.match(validateWithdrawal({ ...ok, amount: 3000 }, 2500), /insuffisant/);
  assert.match(validateWithdrawal({ ...ok, method: 'mtn_ci' }, 5000), /Réseau/);
  assert.match(validateWithdrawal({ ...ok, country: 'FR' }, 5000), /Pays/);
  assert.match(validateWithdrawal({ ...ok, msisdn: '123' }, 5000), /Numéro/);
  assert.match(validateWithdrawal({ ...ok, amount: 2000.5 }, 5000), /invalide/);
});

test('numéros : indicatif retiré', () => {
  assert.equal(normalizeMsisdn('+226 70 12 34 56', 'BF'), '70123456');
  assert.equal(normalizeMsisdn('0022670123456', 'BF'), '70123456');
  assert.equal(normalizeMsisdn('70 12 34 56', 'BF'), '70123456');
  assert.equal(normalizeMsisdn('0197123456', 'BJ'), '0197123456');
});

test('codes de parrainage', () => {
  let i = 0;
  const code = randomCode(6, (n) => i++ % n);
  assert.equal(code.length, 6);
  assert.doesNotMatch(code, /[01IO]/);
  assert.equal(normalizeReferralCode(' ab-c2 d3 '), 'ABC2D3');
});

test('signature des webhooks SasPay', () => {
  const secret = 'whsec_test';
  const body = Buffer.from('{"event":"transaction.success","data":{"id":"x"}}');
  const ts = '1766500000';
  const sig = createHmac('sha256', secret).update(`${ts}.`).update(body).digest('hex');
  assert.equal(webhookIsValid(body, sig, ts, secret, 1766500100), true);
  assert.equal(webhookIsValid(body, sig, ts, secret, 1766500400), false, 'trop vieux');
  assert.equal(webhookIsValid(body, sig.replace(/.$/, '0'), ts, 'autre', 1766500100), false);
  assert.equal(webhookIsValid(Buffer.from('{}'), sig, ts, secret, 1766500100), false, 'corps modifié');
});
