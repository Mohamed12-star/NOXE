import { HttpError, json, readJson, requireAdmin, preflight, route } from '../../lib/http.js';
import { db, FieldValue } from '../../lib/firebase.js';
import { loadEspnToday, mergeFixtures } from '../../lib/espn.js';
import {
  BETS_VERSION, CATEGORIES, checkGeneration, DEFAULT_BETS, fillMissingLogos, loadFixtures, mergeExtraBets, model,
  draftCategories, pickCategories, pickMontante, startGeneration,
} from '../../lib/ai.js';

// Lecture des matchs et classements sur football-data.org comprise.
export const maxDuration = 60;

const drafts = db.collection('ai_drafts');
const settings = db.collection('config').doc('ai');

// Erreurs de l'agent IA -> message lisible par l'admin (sans masquer la cause).
async function ai(fn) {
  try {
    return await fn();
  } catch (e) {
    if (e instanceof HttpError) throw e;
    if (e?.code === 'config' || e?.code === 'ai') throw new HttpError(e.code === 'config' ? 503 : 502, e.message);
    throw e;
  }
}

// POST /api/admin/ai-coupons
//   { action: 'settings' }                         -> paris autorisés et consignes enregistrés
//   { action: 'start', bets, instructions, categories, montante?, footballKey } -> lance l'IA, renvoie { draftId }
//     montante = { day, target, challenge } : un coupon pour un jour du Défi Montant
//   { action: 'check', draftId }                   -> { status: running | ready | failed, error, coupons }
//   { action: 'latest', montante? }                -> dernier brouillon non publié (ou rien)
//   { action: 'published', draftId }               -> marque le brouillon comme publié
export const POST = route(async (request) => {
  const admin = await requireAdmin(request);
  const body = await readJson(request);

  switch (body.action) {
    case 'settings': {
      const s = (await settings.get()).data() ?? {};
      // Liste enregistrée avant les corners / cartons : on y ajoute les nouveaux paris une fois.
      const bets = !s.bets ? DEFAULT_BETS : (s.betsVersion ?? 1) < BETS_VERSION ? mergeExtraBets(s.bets) : s.bets;
      return json({
        bets,
        instructions: s.instructions || '',
        categories: Array.isArray(s.categories) ? pickCategories(s.categories) : CATEGORIES,
      });
    }

    case 'start': {
      const bets = String(body.bets ?? '').trim().slice(0, 3000) || DEFAULT_BETS;
      const instructions = String(body.instructions ?? '').trim().slice(0, 3000);
      const categories = pickCategories(body.categories);
      // Montante (Défi Montant) : un seul coupon, pour un jour, à la cote visée.
      const montante = pickMontante(body.montante);
      const running = await drafts.where('status', '==', 'running').limit(10).get();
      const recent = running.docs.find((d) => Date.now() - (d.get('createdAt')?.toMillis?.() ?? 0) < 15 * 60_000
        && (pickMontante(d.get('montante'))?.category ?? null) === (montante?.category ?? null));
      if (recent) return json({ draftId: recent.id, alreadyRunning: true });

      // Clé football-data : celle de Vercel si elle existe, sinon celle de l'app admin.
      const footballKey = process.env.FOOTBALL_DATA_API_KEY || String(body.footballKey ?? '').trim();
      // COTE 50+ : matchs d'aujourd'hui seulement, tous championnats (football-data + ESPN).
      const wants50 = !montante && categories.includes('COTE 50+ VIP');
      const now = new Date();
      let fixtures = await ai(() => loadFixtures(footballKey, now, { todayOnly: wants50 }));
      if (wants50) fixtures = mergeFixtures(fixtures, await loadEspnToday(now));
      if (fixtures.length === 0 && wants50) {
        throw new HttpError(422, "Plus aucun match à venir aujourd'hui. Créez le COTE 50+ demain matin, "
          + 'quand la journée commence.');
      }
      if (fixtures.length === 0) {
        throw new HttpError(422, "Aucun match à venir dans les 7 prochains jours (compétitions de football-data.org). "
          + 'Réessayez un jour de championnat.');
      }
      const responseId = await ai(() => startGeneration({ fixtures, bets, instructions, categories, montante }));
      const ref = drafts.doc();
      await ref.set({
        status: 'running',
        responseId,
        model: model(),
        fixtures,
        bets,
        instructions,
        categories,
        montante,
        createdBy: admin.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
      await settings.set({
        bets, betsVersion: BETS_VERSION, instructions, ...(montante ? {} : { categories }), updatedAt: FieldValue.serverTimestamp() }, { merge: true });
      return json({ draftId: ref.id });
    }

    case 'check': {
      const ref = drafts.doc(String(body.draftId || 'x'));
      const snap = await ref.get();
      if (!snap.exists) throw new HttpError(404, 'Brouillon introuvable.');
      const draft = snap.data();
      if (draft.status !== 'running') {
        return json({ status: draft.status, error: draft.error ?? null, coupons: draft.coupons ?? [], warning: draft.warning ?? null });
      }

      const result = await ai(() => checkGeneration(draft.responseId, draft.fixtures ?? [], draftCategories(draft)));
      if (result.status === 'running') return json({ status: 'running' });
      if (result.status === 'failed') {
        await ref.update({ status: 'failed', error: result.error });
        return json({ status: 'failed', error: result.error });
      }
      if (result.coupons.length === 0) {
        const error = "L'IA n'a trouvé aucun match exploitable. Relancez ou ajoutez des consignes.";
        await ref.update({ status: 'failed', error });
        return json({ status: 'failed', error });
      }
      const coupons = await fillMissingLogos(result.coupons);
      const warning = cote50Warning(draft, coupons);
      await ref.update({ status: 'ready', coupons, warning, usage: result.usage, readyAt: FieldValue.serverTimestamp() });
      return json({ status: 'ready', coupons, warning });
    }

    case 'latest': {
      // Écran normal : dernier brouillon hors montante ; montante : celui de ce jour.
      const wanted = pickMontante(body.montante)?.category ?? null;
      const last = await drafts.orderBy('createdAt', 'desc').limit(10).get();
      const doc = last.docs.find((d) => (pickMontante(d.get('montante'))?.category ?? null) === wanted);
      if (!doc || !['running', 'ready'].includes(doc.get('status'))) return json({ draftId: null });
      return json({
        draftId: doc.id, status: doc.get('status'), coupons: doc.get('coupons') ?? [], montante: doc.get('montante') ?? null,
        warning: doc.get('warning') ?? null,
      });
    }

    case 'published': {
      const ref = drafts.doc(String(body.draftId || 'x'));
      await ref.update({ status: 'published', publishedAt: FieldValue.serverTimestamp() });
      return json({ status: 'published' });
    }

    default:
      throw new HttpError(400, 'Action inconnue.');
  }
});

export const OPTIONS = preflight;

/** COTE 50+ demandé mais absent ou sous 50 : on le dit à l'admin. */
function cote50Warning(draft, coupons) {
  if (!(draft.categories ?? []).includes('COTE 50+ VIP') || draft.montante) return null;
  const c = coupons.find((x) => x.category === 'COTE 50+ VIP');
  const n = (draft.fixtures ?? []).length;
  if (!c) return `COTE 50+ non créé : seulement ${n} matchs à venir aujourd'hui. `
    + 'Relancez avec seulement « COTE 50+ VIP » coché, ou ajoutez des matchs à la main.';
  if (c.totalOdds < 50) return `COTE 50+ à ${String(c.totalOdds).replace('.', ',')} seulement (${n} matchs aujourd'hui). `
    + 'Ajoutez un match dans « Gérer les coupons » après publication, ou relancez.';
  return null;
}
