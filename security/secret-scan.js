// Cherche des clés secrètes oubliées dans le code, la PWA compilée et l'APK : npm run secrets
// N'affiche jamais un secret en entier.
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const SKIP = new Set(['node_modules', '.git', '.dart_tool', 'build', '.gradle', '.idea', '.vercel', 'security']);
const PATTERNS = [
  ['clé SasPay', /sk_(live|test)_[A-Za-z0-9_-]{16,}/],
  ['clé OpenAI', /sk-(proj-)?[A-Za-z0-9_-]{30,}/],
  ['clé privée (compte de service Firebase)', /-----BEGIN (RSA )?PRIVATE KEY-----/],
  ['secret de webhook', /SASPAY_WEBHOOK_SECRET\s*=\s*[0-9a-f]{32,}/],
  ['jeton football-data', /FOOTBALL_DATA_API_KEY\s*=\s*[0-9a-f]{20,}/],
];
const TEXT = /\.(dart|js|mjs|ts|json|yaml|yml|gradle|kts|properties|xml|html|md|txt|env|rules|plist)$|^\.env/;

let found = 0;
let scanned = 0;
const mask = (s) => `${s.slice(0, 10)}…(${s.length} caractères)`;

function scanText(label, text) {
  for (const [name, re] of PATTERNS) {
    const m = text.match(re);
    if (m) {
      found++;
      console.log(`  ÉCHEC   ${name} dans ${label} : ${mask(m[0])}`);
    }
  }
}

function walk(dir) {
  for (const entry of readdirSync(dir)) {
    if (SKIP.has(entry)) continue;
    const path = join(dir, entry);
    const st = statSync(path);
    if (st.isDirectory()) walk(path);
    else if (TEXT.test(entry) && st.size < 5_000_000) {
      const rel = relative(ROOT, path);
      // Les fichiers .env.local du serveur sont exclus de Git (.gitignore) : on les signale à part.
      if (/\.env(\.|$)/.test(entry) && !entry.endsWith('.example')) {
        const txt = readFileSync(path, 'utf8');
        if (PATTERNS.some(([, re]) => re.test(txt))) console.log(`  NOTE    secret local (non publié, ignoré par Git) : ${rel}`);
        continue;
      }
      scanned++;
      scanText(rel, readFileSync(path, 'utf8'));
    }
  }
}

console.log('\nCode source');
walk(ROOT);

console.log(`  ${scanned} fichiers lus`);
console.log('\nFichiers livrés aux utilisateurs');
for (const file of ['build/web/main.dart.js', 'build/web/index.html', 'build/app/outputs/flutter-apk/app-release.apk', 'build/web/n23-pronos.apk']) {
  const path = join(ROOT, file);
  if (!existsSync(path)) continue;
  // latin1 : lit aussi les fichiers binaires (APK) caractère par caractère.
  scanText(file, readFileSync(path, 'latin1'));
  console.log(`  vérifié ${file}`);
}

console.log(found ? `\n${found} secret(s) exposé(s) : à retirer et à changer.` : '\nAucun secret exposé.');
process.exitCode = found ? 1 : 0;
