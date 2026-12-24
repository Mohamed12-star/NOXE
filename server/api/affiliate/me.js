import { json, requireUser, preflight, route } from '../../lib/http.js';
import { ensureAffiliate } from '../../lib/wallet.js';

// POST /api/affiliate/me : crée (si besoin) le portefeuille et le code de parrainage.
export const POST = route(async (request) => {
  const user = await requireUser(request);
  const affiliate = await ensureAffiliate(user);
  return json({ code: affiliate.code });
});

export const OPTIONS = preflight;
