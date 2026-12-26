import { HttpError, json, readJson, requireAdmin, preflight, route } from '../../lib/http.js';
import { db, FieldValue } from '../../lib/firebase.js';
import {
  BETS_VERSION, CATEGORIES, checkGeneration, DEFAULT_BETS, fillMissingLogos, loadFixtures, mergeExtraBets, model,
  pickCategories, startGeneration,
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
//   { action: 'start', bets, instructions, categories, footballKey } -> lance l'IA, renvoie { draftId }
//   { action: 'check', draftId }                   -> { status: running | ready | failed, error, coupons }
//   { action: 'latest' }                           -> dernier brouillon non publié (ou rien)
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
      const running = await drafts.where('status', '==', 'running').limit(1).get();
      const recent = running.docs.find((d) => Date.now() - (d.get('createdAt')?.toMillis?.() ?? 0) < 15 * 60_000);
      if (recent) return json({ draftId: recent.id, alreadyRunning: true });

      // Clé football-data : celle de Vercel si elle existe, sinon celle de l'app admin.
      const footballKey = process.env.FOOTBALL_DATA_API_KEY || String(body.footballKey ?? '').trim();
      const fixtures = await ai(() => loadFixtures(footballKey));
      if (fixtures.length === 0) {
        throw new HttpError(422, "Aucun match à venir dans les 7 prochains jours (compétitions de football-data.org). "
          + 'Réessayez un jour de championnat.');
      }
      const responseId = await ai(() => startGeneration({ fixtures, bets, instructions, categories }));
      const ref = drafts.doc();
      await ref.set({
        status: 'running',
        responseId,
        model: model(),
        fixtures,
        bets,
        instructions,
        categories,
        createdBy: admin.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
      await settings.set({ bets, betsVersion: BETS_VERSION, instructions, categories, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
      return json({ draftId: ref.id });
    }

    case 'check': {
      const ref = drafts.doc(String(body.draftId || 'x'));
      const snap = await ref.get();
      if (!snap.exists) throw new HttpError(404, 'Brouillon introuvable.');
      const draft = snap.data();
      if (draft.status !== 'running') {
        return json({ status: draft.status, error: draft.error ?? null, coupons: draft.coupons ?? [] });
      }

      const result = await ai(() => checkGeneration(draft.responseId, draft.fixtures ?? [], pickCategories(draft.categories)));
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
      await ref.update({ status: 'ready', coupons, usage: result.usage, readyAt: FieldValue.serverTimestamp() });
      return json({ status: 'ready', coupons });
    }

    case 'latest': {
      const last = await drafts.orderBy('createdAt', 'desc').limit(1).get();
      const doc = last.docs[0];
      if (!doc || !['running', 'ready'].includes(doc.get('status'))) return json({ draftId: null });
      return json({ draftId: doc.id, status: doc.get('status'), coupons: doc.get('coupons') ?? [] });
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
