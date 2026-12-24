// N23 Pronos — cache de la PWA pour des ouvertures quasi instantanées.
// - Moteur Flutter, SDK Firebase et polices (adresses versionnées) : cache d'abord.
// - Code de l'app (main.dart.js et ses morceaux) : réseau d'abord, pour que
//   tous les morceaux soient de la même version ; cache si hors ligne.
// - Autres fichiers (images, polices…) : réponse immédiate depuis le cache,
//   mise à jour en fond.
// - Page d'accueil : réseau d'abord, cache si hors ligne.
// Rien d'autre n'est intercepté (connexion Google, Firestore, serveur N23, APK).
const CACHE = 'n23-v2';
const IMMUTABLE_HOSTS = ['www.gstatic.com', 'fonts.gstatic.com'];

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) if (key !== CACHE) await caches.delete(key);
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);

  if (IMMUTABLE_HOSTS.includes(url.hostname)) {
    event.respondWith(cacheFirst(req));
    return;
  }
  if (url.origin !== self.location.origin || url.pathname.startsWith('/__/')) return;
  // L'APK Android (64 Mo) se télécharge toujours depuis le réseau, sans cache.
  if (url.pathname.endsWith('.apk')) return;

  if (req.mode === 'navigate') {
    event.respondWith(networkFirst(req));
  } else if (isAppCode(url.pathname)) {
    event.respondWith(networkFirstCode(req));
  } else {
    event.respondWith(staleWhileRevalidate(req, event));
  }
});

async function cacheFirst(req) {
  const cache = await caches.open(CACHE);
  const hit = await cache.match(req);
  if (hit) return hit;
  const res = await fetch(req);
  if (res.ok || res.type === 'opaque') cache.put(req, res.clone());
  return res;
}

async function staleWhileRevalidate(req, event) {
  const cache = await caches.open(CACHE);
  const hit = await cache.match(req, { ignoreSearch: true });
  const update = fetch(req).then((res) => {
    if (res.ok) cache.put(req, res.clone());
    return res;
  });
  if (hit) {
    event.waitUntil(update.catch(() => {}));
    return hit;
  }
  return update;
}

// Code de l'app (programme principal + morceaux chargés à la demande) : toujours
// la même version ensemble. Le réseau d'abord (réponse « 304 » rapide si rien
// n'a changé), le cache seulement hors ligne.
function isAppCode(path) {
  return path === '/main.dart.js' || path === '/flutter_bootstrap.js' || path.endsWith('.part.js');
}

async function networkFirstCode(req) {
  const cache = await caches.open(CACHE);
  try {
    const res = await fetch(req, { cache: 'no-cache' });
    if (res.ok) cache.put(req, res.clone());
    return res;
  } catch (e) {
    return (await cache.match(req, { ignoreSearch: true })) || Response.error();
  }
}

async function networkFirst(req) {
  const cache = await caches.open(CACHE);
  try {
    const res = await fetch(req);
    if (res.ok) cache.put('/', res.clone());
    return res;
  } catch (e) {
    return (await cache.match('/')) || Response.error();
  }
}
