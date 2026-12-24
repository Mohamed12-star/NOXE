import { json, readJson, requireUser, preflight, route } from '../../lib/http.js';
import { applyReferralCode } from '../../lib/wallet.js';

// POST /api/affiliate/apply  { code } : le filleul saisit le code de son parrain.
export const POST = route(async (request) => {
  const user = await requireUser(request);
  const { code } = await readJson(request);
  return json(await applyReferralCode(user, code));
});

export const OPTIONS = preflight;
