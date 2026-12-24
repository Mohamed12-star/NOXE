import { HttpError, json, readJson, requireAdmin, preflight, route } from '../../lib/http.js';
import { approveWithdrawal, markWithdrawalPaid, refreshWithdrawal, rejectWithdrawal } from '../../lib/wallet.js';

// POST /api/admin/withdrawal  { id, action: approve | refresh | mark_paid | reject, note }
export const POST = route(async (request) => {
  const admin = await requireAdmin(request);
  const { id, action, note } = await readJson(request);
  if (typeof id !== 'string' || !id) throw new HttpError(400, 'Retrait inconnu.');

  switch (action) {
    case 'approve':
      return json(await approveWithdrawal(admin, id));
    case 'refresh':
      return json(await refreshWithdrawal(id));
    case 'mark_paid':
      return json({ status: (await markWithdrawalPaid(admin, id, note)).status });
    case 'reject':
      return json({ status: (await rejectWithdrawal(admin, id, note)).status });
    default:
      throw new HttpError(400, 'Action inconnue.');
  }
});

export const OPTIONS = preflight;
