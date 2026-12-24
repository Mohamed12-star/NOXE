// Contrôles en ligne, sans rien écrire ni payer : npm run live
// Joue un visiteur malveillant contre le serveur N23, la PWA et Firestore.
const SERVER = process.env.N23_SERVER ?? 'https://n23-server.vercel.app';
const PWA = process.env.N23_PWA ?? 'https://n23-pronos.vercel.app';
const FIRESTORE = 'https://firestore.googleapis.com/v1/projects/noxe-pronos/databases/(default)/documents';

let failures = 0;
const ok = (label) => console.log(`  OK      ${label}`);
const ko = (label, detail) => {
  failures++;
  console.log(`  ÉCHEC   ${label}${detail ? ` -> ${detail}` : ''}`);
};
const warn = (label) => console.log(`  CONSEIL ${label}`);

async function call(url, init = {}) {
  const res = await fetch(url, { redirect: 'manual', signal: AbortSignal.timeout(30000), ...init });
  const text = await res.text().catch(() => '');
  return { status: res.status, headers: res.headers, text };
}

const post = (path, body, headers = {}) =>
  call(`${SERVER}${path}`, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify(body) });

console.log('\nServeur : toutes les routes exigent une connexion');
const routes = [
  ['/api/checkout', { planId: 'month' }],
  ['/api/order-status', { sessionId: 'x' }],
  ['/api/affiliate/me', {}],
  ['/api/affiliate/apply', { code: 'ABCDEF' }],
  ['/api/affiliate/withdraw', { amount: 999999, country: 'BF', method: 'orange_bf', msisdn: '70000000', fullName: 'X' }],
  ['/api/admin/withdrawal', { id: 'x', action: 'mark_paid' }],
  ['/api/admin/ai-coupons', {}],
];
for (const [path, body] of routes) {
  const anon = await post(path, body);
  anon.status === 401 ? ok(`${path} sans connexion -> 401`) : ko(`${path} sans connexion`, `${anon.status} ${anon.text.slice(0, 80)}`);
  const forged = await post(path, body, { authorization: 'Bearer faux.jeton.signature' });
  forged.status === 401 ? ok(`${path} faux jeton -> 401`) : ko(`${path} faux jeton`, `${forged.status}`);
}

console.log('\nServeur : site pirate (CORS)');
const evil = await call(`${SERVER}/api/checkout`, {
  method: 'OPTIONS',
  headers: { origin: 'https://site-pirate.example', 'access-control-request-method': 'POST' },
});
evil.headers.get('access-control-allow-origin')
  ? ko('un site inconnu est autorisé', evil.headers.get('access-control-allow-origin'))
  : ok('un site inconnu ne peut pas appeler le serveur');
const good = await call(`${SERVER}/api/checkout`, {
  method: 'OPTIONS',
  headers: { origin: PWA, 'access-control-request-method': 'POST' },
});
good.headers.get('access-control-allow-origin') === PWA ? ok('la PWA N23 est autorisée') : ko('la PWA N23 est bloquée');

console.log('\nServeur : webhook SasPay');
const fake = await post('/api/webhook', { event: 'transaction.success', data: {} }, {
  'x-webhook-event': 'transaction.success',
  'x-webhook-signature': '0'.repeat(64),
  'x-webhook-timestamp': String(Math.floor(Date.now() / 1000)),
});
fake.status === 401 ? ok('faux paiement réussi refusé (401)') : ko('faux paiement réussi accepté', `${fake.status}`);
const probe = await call(`${SERVER}/api/webhook`);
probe.status === 200 ? ok('SasPay peut vérifier l’adresse (200)') : ko('vérification de l’adresse', `${probe.status}`);

console.log('\nServeur : erreurs sans fuite d’information');
const broken = await call(`${SERVER}/api/checkout`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: '{pas du json' });
/stack|at \w+ \(|node_modules|firebase-admin/i.test(broken.text) ? ko('une erreur affiche du code interne', broken.text.slice(0, 80)) : ok('erreurs propres');

console.log('\nFirestore en direct : visiteur sans compte (lecture seule)');
for (const col of ['users', 'activation_keys', 'affiliates', 'orders', 'withdrawals', 'referral_codes', 'promo_proofs', 'ideas', 'rewards']) {
  const r = await call(`${FIRESTORE}/${col}?pageSize=1`);
  r.status === 403 || r.status === 401 ? ok(`${col} : liste refusée`) : ko(`${col} : liste accessible !`, `${r.status}`);
}
const pub = await call(`${FIRESTORE}/coupons?pageSize=1`);
pub.status === 200 ? ok('coupons : lecture publique (voulu)') : warn(`coupons : lecture publique ${pub.status}`);
const write = await call(`${FIRESTORE}/coupons?documentId=test-securite`, {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ fields: {} }),
});
write.status === 403 || write.status === 401 ? ok('écriture sans compte refusée') : ko('écriture sans compte acceptée !', `${write.status}`);

console.log('\nPWA');
const http = await call(PWA.replace('https://', 'http://'));
[301, 308].includes(http.status) ? ok('http redirigé vers https') : ko('http non redirigé', `${http.status}`);
const home = await call(PWA);
const h = home.headers;
h.get('strict-transport-security') ? ok('HSTS actif') : warn('pas de HSTS');
h.get('x-content-type-options') === 'nosniff' ? ok('X-Content-Type-Options') : warn('ajouter X-Content-Type-Options: nosniff');
/sameorigin|deny/i.test(h.get('x-frame-options') ?? '') ? ok('protégée contre l’affichage dans un site pirate') : warn('ajouter X-Frame-Options');
/sk_live_|sk_test_|sk-proj-|OPENAI_API_KEY|private_key/.test(home.text) ? ko('secret visible dans la page') : ok('aucun secret dans la page');
const apk = await call(`${PWA}/n23-pronos.apk`, { method: 'HEAD' });
if (apk.status === 200) {
  apk.headers.get('content-type') === 'application/vnd.android.package-archive' ? ok('APK servi comme application Android') : warn(`APK : type ${apk.headers.get('content-type')}`);
} else {
  warn(`APK pas encore en ligne (${apk.status})`);
}

console.log(failures ? `\n${failures} problème(s) trouvé(s).` : '\nAucun problème trouvé.');
process.exitCode = failures ? 1 : 0;
