// Attaques contre les règles Firestore de N23, jouées dans l'émulateur local
// (aucune donnée réelle touchée). Lancer : npm run rules
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  Timestamp,
  updateDoc,
  where,
} from 'firebase/firestore';

const DAY = 24 * 60 * 60 * 1000;
const inDays = (d) => Timestamp.fromMillis(Date.now() + d * DAY);

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, { email: `${uid}@test.n23` }) : env.unauthenticatedContext()).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-n23',
    firestore: { rules: readFileSync(process.env.N23_RULES ?? new URL('../firestore.rules', import.meta.url), 'utf8'), host: '127.0.0.1', port: 8085 },
  });
});
after(() => env.cleanup());

// Données de départ, écrites sans règles (comme le ferait le serveur).
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, 'users/admin'), { role: 'admin', email: 'admin@test.n23' });
    await setDoc(doc(f, 'users/alice'), { role: 'free', referredByCode: 'PARR01' });
    await setDoc(doc(f, 'users/bob'), { role: 'free' });
    await setDoc(doc(f, 'activation_keys/WEEKKEY00001'), { days: 7, used: false });
    await setDoc(doc(f, 'activation_keys/WEEKKEY00002'), { days: 7, used: false });
    await setDoc(doc(f, 'activation_keys/ALICEACTIVE1'), { days: 7, used: true, uid: 'alice', expiresAt: inDays(5) });
    await setDoc(doc(f, 'orders/o1'), { uid: 'alice', status: 'pending' });
    await setDoc(doc(f, 'affiliates/alice'), { uid: 'alice', balance: 500, code: 'ALIC01' });
    await setDoc(doc(f, 'withdrawals/w1'), { uid: 'alice', status: 'pending', amount: 2000 });
    await setDoc(doc(f, 'referral_codes/ALIC01'), { uid: 'alice' });
    await setDoc(doc(f, 'casino_games/aviator'), { rtp: 0.97 });
    await setDoc(doc(f, 'rewards/r1'), { uid: 'alice', keyId: 'WEEKKEY00002', days: 30, claimed: false });
    await setDoc(doc(f, 'ideas/i1'), { uid: 'alice', name: 'Alice', text: 'Une idée', read: false });
    await setDoc(doc(f, 'promo_proofs/p1'), { uid: 'alice', status: 'pending', referredByCode: 'PARR01' });
  });
});

describe('Profils et rôle admin', () => {
  test('un nouveau compte se crée en "free"', () =>
    assertSucceeds(setDoc(doc(db('carol'), 'users/carol'), { role: 'free', email: 'c@x', displayName: 'C' })));
  test('impossible de se créer admin', () => assertFails(setDoc(doc(db('carol'), 'users/carol'), { role: 'admin' })));
  test('impossible de se donner un parrain ou "a payé"', () =>
    assertFails(setDoc(doc(db('carol'), 'users/carol'), { role: 'free', hasPaid: true, referredBy: 'alice' })));
  test('impossible de modifier son profil (ex. devenir admin)', () =>
    assertFails(updateDoc(doc(db('bob'), 'users/bob'), { role: 'admin' })));
  test("impossible de lire le profil d'un autre", () => assertFails(getDoc(doc(db('bob'), 'users/alice'))));
  test('chacun lit son profil', () => assertSucceeds(getDoc(doc(db('bob'), 'users/bob'))));
});

describe('Contenus publics (coupons, annonces, config)', () => {
  for (const path of ['coupons/c1', 'announcements/a1', 'config/app', 'challenges/d1', 'coupon_codes/vip']) {
    test(`${path} : lecture libre`, () => assertSucceeds(getDoc(doc(db(null), path))));
    test(`${path} : un membre ne peut pas écrire`, () => assertFails(setDoc(doc(db('bob'), path), { x: 1 })));
    test(`${path} : l'admin écrit`, () => assertSucceeds(setDoc(doc(db('admin'), path), { x: 1 })));
  }
  test("réponse officielle à une annonce : interdite au membre", () =>
    assertFails(setDoc(doc(db('bob'), 'announcements/a1/replies/r'), { text: 'faux admin' })));
});

describe('Clés VIP', () => {
  test('activer une clé neuve pour sa durée', () =>
    assertSucceeds(
      updateDoc(doc(db('bob'), 'activation_keys/WEEKKEY00001'), { used: true, uid: 'bob', email: 'b', expiresAt: inDays(7) }),
    ));
  test('FAILLE CORRIGÉE : clé de 7 jours activée pour 400 jours', () =>
    assertFails(
      updateDoc(doc(db('bob'), 'activation_keys/WEEKKEY00001'), { used: true, uid: 'bob', expiresAt: inDays(400) }),
    ));
  test('clé de 7 jours activée pour 9 jours : refusé', () =>
    assertFails(updateDoc(doc(db('bob'), 'activation_keys/WEEKKEY00001'), { used: true, uid: 'bob', expiresAt: inDays(9) })));
  test('à la suite de son abonnement en cours (5 j + 7 j)', () =>
    assertSucceeds(
      updateDoc(doc(db('alice'), 'activation_keys/WEEKKEY00001'), {
        used: true,
        uid: 'alice',
        expiresAt: inDays(12),
        stackedOn: 'ALICEACTIVE1',
      }),
    ));
  test("à la suite de son abonnement, mais trop long : refusé", () =>
    assertFails(
      updateDoc(doc(db('alice'), 'activation_keys/WEEKKEY00001'), {
        used: true,
        uid: 'alice',
        expiresAt: inDays(40),
        stackedOn: 'ALICEACTIVE1',
      }),
    ));
  test("à la suite de l'abonnement d'un AUTRE : refusé", () =>
    assertFails(
      updateDoc(doc(db('bob'), 'activation_keys/WEEKKEY00001'), {
        used: true,
        uid: 'bob',
        expiresAt: inDays(12),
        stackedOn: 'ALICEACTIVE1',
      }),
    ));
  test('changer la durée de la clé : refusé', () =>
    assertFails(updateDoc(doc(db('bob'), 'activation_keys/WEEKKEY00001'), { used: true, uid: 'bob', days: 365, expiresAt: inDays(7) })));
  test("activer une clé pour le compte d'un autre : refusé", () =>
    assertFails(updateDoc(doc(db('bob'), 'activation_keys/WEEKKEY00001'), { used: true, uid: 'alice', expiresAt: inDays(7) })));
  test("voler la clé déjà active d'un autre : refusé", () =>
    assertFails(updateDoc(doc(db('bob'), 'activation_keys/ALICEACTIVE1'), { uid: 'bob' })));
  test("prolonger sa propre clé active : refusé", () =>
    assertFails(updateDoc(doc(db('alice'), 'activation_keys/ALICEACTIVE1'), { expiresAt: inDays(300) })));
  test("lire la clé active d'un autre : refusé", () => assertFails(getDoc(doc(db('bob'), 'activation_keys/ALICEACTIVE1'))));
  test('lister toutes les clés : refusé', () => assertFails(getDocs(collection(db('bob'), 'activation_keys'))));
  test('lister ses propres clés', () =>
    assertSucceeds(getDocs(query(collection(db('alice'), 'activation_keys'), where('uid', '==', 'alice')))));
  test('fabriquer une clé : refusé', () =>
    assertFails(setDoc(doc(db('bob'), 'activation_keys/FAKEKEY00001'), { days: 365, used: false })));
  test('sans connexion : refusé', () => assertFails(getDoc(doc(db(null), 'activation_keys/WEEKKEY00001'))));
});

describe('Argent : commandes, portefeuille, retraits', () => {
  test('lire sa commande', () => assertSucceeds(getDoc(doc(db('alice'), 'orders/o1'))));
  test("lire la commande d'un autre : refusé", () => assertFails(getDoc(doc(db('bob'), 'orders/o1'))));
  test('marquer sa commande payée : refusé', () => assertFails(updateDoc(doc(db('alice'), 'orders/o1'), { status: 'paid' })));
  test('se créditer le portefeuille : refusé', () =>
    assertFails(updateDoc(doc(db('alice'), 'affiliates/alice'), { balance: 1000000 })));
  test("lire le portefeuille d'un autre : refusé", () => assertFails(getDoc(doc(db('bob'), 'affiliates/alice'))));
  test('lister tous les portefeuilles : refusé', () => assertFails(getDocs(collection(db('bob'), 'affiliates'))));
  test('inventer une commission : refusé', () =>
    assertFails(addDoc(collection(db('bob'), 'wallet_transactions'), { uid: 'bob', amount: 50000 })));
  test('valider son propre retrait : refusé', () =>
    assertFails(updateDoc(doc(db('alice'), 'withdrawals/w1'), { status: 'paid' })));
  test('lire les codes de parrainage : refusé', () => assertFails(getDoc(doc(db('bob'), 'referral_codes/ALIC01'))));
});

describe('Casino', () => {
  test('membre connecté : lecture des réglages', () => assertSucceeds(getDoc(doc(db('bob'), 'casino_games/aviator'))));
  test('sans connexion : refusé', () => assertFails(getDoc(doc(db(null), 'casino_games/aviator'))));
  test('modifier le moteur : refusé au membre', () =>
    assertFails(updateDoc(doc(db('bob'), 'casino_games/aviator'), { rtp: 2 })));
  test("écrire l'historique : refusé au membre", () =>
    assertFails(addDoc(collection(db('bob'), 'casino_games/aviator/history'), { x: 1 })));
  test('historique jamais modifiable, même admin', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'casino_games/aviator/history/h1'), { x: 1 }));
    await assertFails(updateDoc(doc(db('admin'), 'casino_games/aviator/history/h1'), { x: 2 }));
  });
  test("analyse au nom d'un autre : refusé", () =>
    assertFails(addDoc(collection(db('bob'), 'casino_analyses'), { uid: 'alice' })));
});

describe('Idées', () => {
  const idea = (uid, extra = {}) => ({ uid, name: 'Bob', text: 'Ajouter le basket', read: false, ...extra });
  test('envoyer une idée', () => assertSucceeds(addDoc(collection(db('bob'), 'ideas'), idea('bob'))));
  test("au nom d'un autre : refusé", () => assertFails(addDoc(collection(db('bob'), 'ideas'), idea('alice'))));
  test('déjà « lue » : refusé', () => assertFails(addDoc(collection(db('bob'), 'ideas'), idea('bob', { read: true }))));
  test('texte géant : refusé', () =>
    assertFails(addDoc(collection(db('bob'), 'ideas'), idea('bob', { text: 'x'.repeat(5000) }))));
  test('champ en trop : refusé', () => assertFails(addDoc(collection(db('bob'), 'ideas'), idea('bob', { role: 'admin' }))));
  test("lire l'idée d'un autre : refusé", () => assertFails(getDoc(doc(db('bob'), 'ideas/i1'))));
  test('marquer lue : réservé à l’admin', async () => {
    await assertFails(updateDoc(doc(db('alice'), 'ideas/i1'), { read: true }));
    await assertSucceeds(updateDoc(doc(db('admin'), 'ideas/i1'), { read: true }));
  });
});

describe('Preuves du code N23', () => {
  const proof = (uid, extra = {}) => ({
    uid,
    referredByCode: '',
    name: 'Bob',
    bookmaker: '1xBet',
    accountId: '123456',
    contact: '',
    note: '',
    status: 'pending',
    ...extra,
  });
  test('envoyer une preuve en attente', () => assertSucceeds(addDoc(collection(db('bob'), 'promo_proofs'), proof('bob'))));
  test('se déclarer « validé » : refusé', () =>
    assertFails(addDoc(collection(db('bob'), 'promo_proofs'), proof('bob', { status: 'approved' }))));
  test("s'attribuer un faux parrain : refusé", () =>
    assertFails(addDoc(collection(db('bob'), 'promo_proofs'), proof('bob', { referredByCode: 'ALIC01' }))));
  test('son vrai parrain (enregistré par le serveur)', () =>
    assertSucceeds(addDoc(collection(db('alice'), 'promo_proofs'), proof('alice', { referredByCode: 'PARR01' }))));
  test('valider sa propre preuve : refusé', () =>
    assertFails(updateDoc(doc(db('alice'), 'promo_proofs/p1'), { status: 'approved' })));
  test("l'admin valide", () => assertSucceeds(updateDoc(doc(db('admin'), 'promo_proofs/p1'), { status: 'approved' })));
  test('statut inventé, même admin : refusé', () =>
    assertFails(updateDoc(doc(db('admin'), 'promo_proofs/p1'), { status: 'payé' })));
});

describe('Récompenses (mois VIP offerts)', () => {
  test('voir ses récompenses', () => assertSucceeds(getDoc(doc(db('alice'), 'rewards/r1'))));
  test("voir celles d'un autre : refusé", () => assertFails(getDoc(doc(db('bob'), 'rewards/r1'))));
  test('se créer une récompense : refusé', () =>
    assertFails(setDoc(doc(db('bob'), 'rewards/r2'), { uid: 'bob', days: 365, claimed: false })));
  test('marquer la sienne activée', () => assertSucceeds(updateDoc(doc(db('alice'), 'rewards/r1'), { claimed: true })));
  test('changer sa durée : refusé', () => assertFails(updateDoc(doc(db('alice'), 'rewards/r1'), { claimed: true, days: 365 })));
  test("prendre celle d'un autre : refusé", () =>
    assertFails(updateDoc(doc(db('bob'), 'rewards/r1'), { claimed: true })));
  test('progression : le parrain ne peut pas la gonfler', () =>
    assertFails(setDoc(doc(db('alice'), 'referral_progress/alice'), { validated: 100 })));
});

describe('Tout le reste', () => {
  test('collection inconnue : refusé', () => assertFails(setDoc(doc(db('bob'), 'hack/x'), { x: 1 })));
  test('supprimer un coupon : refusé au membre', () => assertFails(deleteDoc(doc(db('bob'), 'coupons/c1'))));
});
