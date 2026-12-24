import { json, readJson, requireUser, preflight, route } from '../../lib/http.js';
import { requestWithdrawal } from '../../lib/wallet.js';

// POST /api/affiliate/withdraw  { amount, country, method, msisdn, fullName }
export const POST = route(async (request) => {
  const user = await requireUser(request);
  const body = await readJson(request);
  return json(await requestWithdrawal(user, body));
});

export const OPTIONS = preflight;
