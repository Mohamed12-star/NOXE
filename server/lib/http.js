import { auth, db } from './firebase.js';

export class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });
}

/** Utilisateur connecté (jeton Firebase envoyé par l'app). */
export async function requireUser(request) {
  const header = request.headers.get('authorization') ?? '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : '';
  if (!token) throw new HttpError(401, 'Connectez-vous pour continuer.');
  try {
    return await auth.verifyIdToken(token);
  } catch {
    throw new HttpError(401, 'Session expirée. Reconnectez-vous.');
  }
}

/** Administrateur : users/{uid}.role == "admin" (comme les règles Firestore). */
export async function requireAdmin(request) {
  const user = await requireUser(request);
  const snap = await db.collection('users').doc(user.uid).get();
  if (snap.get('role') !== 'admin') throw new HttpError(403, 'Réservé à l’administrateur.');
  return user;
}

export async function readJson(request) {
  try {
    return await request.json();
  } catch {
    throw new HttpError(400, 'Requête invalide.');
  }
}

/** Enveloppe commune des routes POST : erreurs connues -> message lisible. */
export function route(handler) {
  return async (request) => {
    try {
      return await handler(request);
    } catch (error) {
      if (error instanceof HttpError) return json({ error: error.message }, error.status);
      // Clé SasPay pas encore configurée (dossier en cours de validation).
      if (error?.code === 'config') {
        return json({ error: 'Paiement bientôt disponible. Réessayez plus tard.' }, 503);
      }
      console.error(error);
      return json({ error: 'Erreur du serveur. Réessayez plus tard.' }, 500);
    }
  };
}
