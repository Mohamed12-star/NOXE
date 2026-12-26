// Agent IA « pronostics du jour » (formule économique) :
// 1. le serveur prend les vrais matchs du jour sur football-data.org (équipes,
//    heures, écussons, logos des compétitions, classements) ;
// 2. ChatGPT (gpt-6-luna, sans recherche internet) choisit les paris et rédige
//    les analyses VIP en se basant sur ces données ;
// 3. le résultat est enregistré comme BROUILLON que l'admin relit avant de publier.
//
// La requête OpenAI tourne en mode « background » : elle peut durer plusieurs
// minutes sans être coupée par la limite de durée des fonctions Vercel.

export const FREE_CATEGORIES = ['COTE 1,5+', 'COTE 2+', 'COTE 5+'];
export const VIP_CATEGORIES = ['COTE 1,5+ VIP', 'COTE 2+ VIP', 'COTE 5+ VIP', 'COTE 50+ VIP'];
export const CATEGORIES = [...FREE_CATEGORIES, ...VIP_CATEGORIES];

// Cote totale minimale du coupon de chaque catégorie.
export const MIN_TOTAL_ODDS = {
  'COTE 1,5+': 1.5, 'COTE 2+': 2, 'COTE 5+': 5,
  'COTE 1,5+ VIP': 1.5, 'COTE 2+ VIP': 2, 'COTE 5+ VIP': 5, 'COTE 50+ VIP': 50,
};

// Paris ajoutés le 26/12/2026 (corners, combinés, cartons) : ajoutés aussi aux
// listes déjà enregistrées par l'admin (voir mergeExtraBets).
export const EXTRA_BETS = [
  'Corners 1re mi-temps : plus de 3,5', 'Corners 1re mi-temps : plus de 4,5',
  'Corners 1re mi-temps : moins de 5,5',
  'Corners (match) : plus de 8,5', 'Corners (match) : plus de 9,5', 'Corners (match) : moins de 11,5',
  'Double chance 12 + les deux équipes marquent',
  'Plus de 2,5 buts + les deux équipes marquent',
  'Cartons : plus de 3,5', 'Cartons : plus de 4,5', 'Cartons : moins de 5,5',
];
export const BETS_VERSION = 2;

/** Ajoute à une liste enregistrée les paris EXTRA_BETS absents (une seule fois). */
export function mergeExtraBets(saved) {
  const lines = String(saved || '').split('\n').map((l) => l.trim()).filter(Boolean);
  const have = new Set(lines.map((l) => l.toLowerCase()));
  return [...lines, ...EXTRA_BETS.filter((b) => !have.has(b.toLowerCase()))].join('\n');
}

export const DEFAULT_BETS = [
  'Victoire domicile (1)', 'Match nul (X)', 'Victoire extérieur (2)',
  'Double chance 1X', 'Double chance X2', 'Double chance 12',
  'Plus de 1,5 buts', 'Plus de 2,5 buts', 'Moins de 3,5 buts',
  'Les deux équipes marquent', 'Les deux équipes marquent : non',
  'Victoire + plus de 1,5 buts', 'Remboursé si match nul',
  ...EXTRA_BETS,
].join('\n');

const OPENAI_BASE = 'https://api.openai.com/v1';
const FOOTBALL_BASE = 'https://api.football-data.org/v4';

export class AiError extends Error {
  constructor(message, code = 'ai') {
    super(message);
    this.code = code;
  }
}

function apiKey() {
  const key = process.env.OPENAI_API_KEY;
  if (!key) throw new AiError("Clé OpenAI absente : ajoutez OPENAI_API_KEY sur Vercel.", 'config');
  return key;
}

export const model = () => process.env.OPENAI_MODEL || 'gpt-6-luna';

// ------------------------------------------------------------ matchs du jour

// Pays des compétitions football-data (code à 3 lettres) -> code drapeau.
const AREA_FLAGS = {
  ENG: 'gb-eng', SCO: 'gb-sct', WAL: 'gb-wls', ESP: 'es', ITA: 'it', GER: 'de', FRA: 'fr',
  NED: 'nl', POR: 'pt', BRA: 'br', BEL: 'be', TUR: 'tr', USA: 'us', ARG: 'ar', MEX: 'mx',
  EUR: 'eu', WOR: 'un', AFR: 'un', SAM: 'un',
};

async function football(path, key) {
  let res;
  try {
    res = await fetch(`${FOOTBALL_BASE}${path}`, {
      headers: { 'X-Auth-Token': key },
      signal: AbortSignal.timeout(15000),
    });
  } catch {
    throw new AiError('football-data.org injoignable, réessayez.');
  }
  if (res.status === 400 || res.status === 401 || res.status === 403) {
    throw new AiError('Clé football-data.org refusée : vérifiez-la dans « Gérer les coupons » (icône clé).', 'config');
  }
  if (res.status === 429) throw new AiError('football-data.org : trop de demandes, réessayez dans une minute.');
  if (!res.ok) throw new AiError(`football-data.org a répondu avec une erreur (${res.status}).`);
  return res.json();
}

const pad = (n) => String(n).padStart(2, '0');
const ymd = (d) => d.toISOString().slice(0, 10);

/** Prochaine journée (GMT) qui a des matchs pas encore commencés : aujourd'hui,
 *  sinon le premier jour suivant (7 jours max, ex. trêve de Noël), avec le
 *  classement des équipes. Chaque match porte sa date `day` (AAAA-MM-JJ). */
export async function loadFixtures(key, now = new Date()) {
  if (!key) {
    throw new AiError("Clé football-data.org absente : ajoutez-la dans « Gérer les coupons » (icône clé).", 'config');
  }
  const today = ymd(now);
  const until = ymd(new Date(now.getTime() + 7 * 86400000));
  const data = await football(`/matches?dateFrom=${today}&dateTo=${until}`, key);
  const upcoming = (data.matches ?? [])
    .filter((m) => ['SCHEDULED', 'TIMED'].includes(m.status))
    .filter((m) => m.utcDate && new Date(m.utcDate) > now);
  const day = upcoming.map((m) => m.utcDate.slice(0, 10)).sort()[0];
  const fixtures = upcoming
    .filter((m) => m.utcDate.startsWith(day))
    .map((m) => {
      const d = new Date(m.utcDate);
      const flag = AREA_FLAGS[m.area?.code] ?? '';
      const time = `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`;
      return {
        day,
        id: m.id,
        competitionCode: m.competition?.code ?? '',
        league: m.competition?.name ?? '',
        leagueLogo: m.competition?.emblem || m.area?.flag || '',
        flagEmoji: flagEmoji(flag),
        // Match d'un autre jour : la date devant l'heure (« 26/12 12:30 »).
        kickoff: day === today ? time : `${day.slice(8, 10)}/${day.slice(5, 7)} ${time}`,
        home: m.homeTeam?.shortName || m.homeTeam?.name || '',
        away: m.awayTeam?.shortName || m.awayTeam?.name || '',
        homeId: m.homeTeam?.id,
        awayId: m.awayTeam?.id,
        homeLogo: m.homeTeam?.crest || '',
        awayLogo: m.awayTeam?.crest || '',
      };
    })
    .filter((f) => f.home && f.away)
    .sort((a, b) => a.kickoff.localeCompare(b.kickoff));

  // Classements (une requête par compétition ; l'offre gratuite en permet 10/min).
  const rows = new Map();
  const codes = [...new Set(fixtures.map((f) => f.competitionCode).filter(Boolean))].slice(0, 8);
  await Promise.all(codes.map(async (code) => {
    try {
      const st = await football(`/competitions/${code}/standings`, key);
      const table = (st.standings ?? []).find((t) => t.type === 'TOTAL')?.table ?? [];
      for (const r of table) {
        rows.set(r.team?.id, `${r.position}e, ${r.points} pts en ${r.playedGames} matchs `
          + `(${r.won}V ${r.draw}N ${r.lost}D, buts ${r.goalsFor}-${r.goalsAgainst})`
          + (r.form ? `, forme ${r.form}` : ''));
      }
    } catch {
      // Coupe sans classement (élimination directe) : on continue sans.
    }
  }));
  for (const f of fixtures) {
    f.homeStanding = rows.get(f.homeId) ?? '';
    f.awayStanding = rows.get(f.awayId) ?? '';
  }
  return fixtures;
}

// ------------------------------------------------------------ ChatGPT

const pickSchema = {
  type: 'object',
  additionalProperties: false,
  required: ['matchId', 'prediction', 'odds', 'analysis', 'confidence', 'alternative'],
  properties: {
    matchId: { type: 'integer', description: 'Identifiant du match dans la liste fournie.' },
    prediction: { type: 'string', description: 'Le pari, en français, pris dans la liste des paris autorisés.' },
    odds: { type: 'number', description: 'Cote décimale estimée, réaliste pour ce pari chez les bookmakers, ex. 1.65.' },
    analysis: {
      type: 'string',
      description: 'VIP : analyse de 3 à 5 phrases basée sur les données fournies. Gratuit : chaîne vide.',
    },
    confidence: { type: 'integer', description: 'Confiance de 1 (faible) à 5 (très forte).' },
    alternative: { type: 'string', description: 'VIP : un pari de secours plus sûr. Gratuit : chaîne vide.' },
  },
};

/** Catégories demandées par l'admin (ordre de l'app) ; toutes si rien de valable. */
export function pickCategories(list) {
  const wanted = Array.isArray(list) ? list.map(String) : [];
  const out = CATEGORIES.filter((c) => wanted.includes(c));
  return out.length ? out : [...CATEGORIES];
}

export function responseSchema(categories = CATEGORIES) {
  const schema = structuredClone(RESPONSE_SCHEMA);
  schema.properties.coupons.items.properties.category.enum = [...categories];
  return schema;
}

export const RESPONSE_SCHEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['coupons'],
  properties: {
    coupons: {
      type: 'array',
      items: {
        type: 'object',
        additionalProperties: false,
        required: ['category', 'picks'],
        properties: {
          category: { type: 'string', enum: CATEGORIES },
          picks: { type: 'array', items: pickSchema },
        },
      },
    },
  },
};

export function buildPrompt({ now = new Date(), fixtures, bets, instructions, categories = CATEGORIES }) {
  const day = fixtures[0]?.day || ymd(now);
  const system = [
    "Tu es l'analyste football de N23 Pronos, une app de pronostics pour l'Afrique de l'Ouest (heure GMT).",
    'Tu choisis les paris UNIQUEMENT parmi les matchs fournis, en te basant sur les données fournies '
      + '(classement, points, victoires/nuls/défaites, buts marqués/encaissés, forme) et sur ta connaissance des équipes.',
    "Tu n'inventes aucun fait précis (blessé, score passé) que tu ne connais pas : reste prudent.",
    'Tu réponds uniquement avec le JSON demandé, en français.',
  ].join('\n');

  const list = fixtures.map((f) => [
    `- id ${f.id} | ${f.kickoff} GMT | ${f.league} | ${f.home} - ${f.away}`,
    f.homeStanding ? `    ${f.home} : ${f.homeStanding}` : '',
    f.awayStanding ? `    ${f.away} : ${f.awayStanding}` : '',
  ].filter(Boolean).join('\n')).join('\n');

  const user = `Pronostics de football du ${day}. Voici les ${fixtures.length} matchs disponibles :
${list}

PARIS AUTORISÉS (utilise uniquement ces types de paris, avec ces mots)
${bets || DEFAULT_BETS}

CATÉGORIES À REMPLIR (uniquement celles-ci ; le produit des cotes d'un coupon doit atteindre la cote indiquée)
${categoryLines(categories)}
Les paris les plus sûrs (confiance la plus forte) vont en VIP. Évite de répéter un match ; s'il y a trop peu
de matchs, un match peut revenir dans une autre catégorie avec un pari différent, et une catégorie impossible
à remplir peut être omise.
CORNERS ET CARTONS : les données fournies n'en parlent pas. Ne les choisis que pour des équipes dont tu connais
bien le style de jeu (équipes offensives qui centrent beaucoup, matchs à enjeu, derbys), avec une cote prudente
et une confiance de 3 au maximum.
${instructions ? `\nCONSIGNES DE L'ADMIN (prioritaires)\n${instructions}\n` : ''}`;
  return { system, user };
}

const CATEGORY_RULES = {
  'COTE 1,5+': '"COTE 1,5+" : 1 ou 2 matchs, cote totale ≥ 1,5',
  'COTE 2+': '"COTE 2+" : 2 ou 3 matchs, cote totale ≥ 2',
  'COTE 5+': '"COTE 5+" : 3 à 5 matchs, cote totale ≥ 5',
  'COTE 1,5+ VIP': '"COTE 1,5+ VIP" : 1 ou 2 matchs, cote totale ≥ 1,5 (les paris les plus sûrs de la journée)',
  'COTE 2+ VIP': '"COTE 2+ VIP" : 2 ou 3 matchs, cote totale ≥ 2',
  'COTE 5+ VIP': '"COTE 5+ VIP" : 3 à 5 matchs, cote totale ≥ 5',
  'COTE 50+ VIP': '"COTE 50+ VIP" : 6 à 10 matchs, cote totale ≥ 50',
};

function categoryLines(categories) {
  const free = categories.filter((c) => FREE_CATEGORIES.includes(c));
  const vip = categories.filter((c) => VIP_CATEGORIES.includes(c));
  const out = [];
  if (free.length) {
    out.push('Gratuit — analyse et pari de secours vides, confiance quand même remplie :');
    out.push(...free.map((c) => `- ${CATEGORY_RULES[c]}`));
  }
  if (vip.length) {
    out.push('VIP — plus approfondi : paris les mieux étudiés, analyse de 3 à 5 phrases (classement, dynamique, '
      + 'attaque et défense, enjeu, avantage du terrain) et un pari de secours plus sûr :');
    out.push(...vip.map((c) => `- ${CATEGORY_RULES[c]}`));
  }
  return out.join('\n');
}

async function openai(path, init = {}) {
  let res;
  try {
    res = await fetch(`${OPENAI_BASE}${path}`, {
      ...init,
      headers: { Authorization: `Bearer ${apiKey()}`, 'Content-Type': 'application/json', ...(init.headers || {}) },
    });
  } catch (e) {
    if (e instanceof AiError) throw e;
    throw new AiError('OpenAI injoignable, réessayez.');
  }
  const payload = await res.json().catch(() => ({}));
  if (!res.ok) {
    const msg = payload?.error?.message || `Erreur OpenAI (${res.status}).`;
    if (res.status === 401) throw new AiError('Clé OpenAI refusée : vérifiez OPENAI_API_KEY sur Vercel.', 'config');
    if (res.status === 429) throw new AiError('OpenAI : crédit épuisé ou trop de demandes. ' + msg);
    throw new AiError(msg);
  }
  return payload;
}

/** Lance la génération ; renvoie l'identifiant de la réponse OpenAI. */
export async function startGeneration({ fixtures, bets, instructions, categories = CATEGORIES, now = new Date() }) {
  const { system, user } = buildPrompt({ now, fixtures, bets, instructions, categories });
  const response = await openai('/responses', {
    method: 'POST',
    body: JSON.stringify({
      model: model(),
      background: true,
      input: [
        { role: 'system', content: system },
        { role: 'user', content: user },
      ],
      text: { format: { type: 'json_schema', name: 'pronostics_du_jour', strict: true, schema: responseSchema(categories) } },
    }),
  });
  return response.id;
}

/** État : { status: running } | { status: done, coupons, usage } | { status: failed, error }. */
export async function checkGeneration(responseId, fixtures, categories = CATEGORIES) {
  const r = await openai(`/responses/${encodeURIComponent(responseId)}`);
  if (r.status === 'queued' || r.status === 'in_progress') return { status: 'running' };
  if (r.status !== 'completed') {
    return { status: 'failed', error: r.error?.message || r.incomplete_details?.reason || `Génération ${r.status}.` };
  }
  let parsed;
  try {
    parsed = JSON.parse(outputText(r));
  } catch {
    return { status: 'failed', error: "Réponse de l'IA illisible, relancez la génération." };
  }
  return { status: 'done', coupons: buildCoupons(parsed, fixtures, categories), usage: r.usage ?? null };
}

export function outputText(response) {
  for (const item of response.output ?? []) {
    if (item.type !== 'message') continue;
    for (const part of item.content ?? []) {
      if (part.type === 'output_text' && part.text) return part.text;
    }
  }
  return '';
}

const clip = (v, n) => String(v ?? '').trim().slice(0, n);

/** Associe chaque pari à son vrai match (les équipes et l'heure viennent de football-data). */
export function buildCoupons(parsed, fixtures, categories = CATEGORIES) {
  const byId = new Map(fixtures.map((f) => [f.id, f]));
  const byCategory = new Map();
  for (const c of parsed?.coupons ?? []) {
    if (!categories.includes(c?.category)) continue;
    const vip = VIP_CATEGORIES.includes(c.category);
    const list = byCategory.get(c.category) ?? [];
    for (const p of c.picks ?? []) {
      const f = byId.get(Number(p.matchId));
      const odds = Math.round(Number(p.odds) * 100) / 100;
      const prediction = clip(p.prediction, 80);
      if (!f || !prediction || !Number.isFinite(odds) || odds <= 1 || odds >= 100) continue;
      if (list.some((m) => m.matchId === f.id)) continue;
      list.push({
        matchId: f.id,
        league: f.league,
        flagEmoji: f.flagEmoji,
        leagueLogo: f.leagueLogo,
        kickoff: f.kickoff,
        home: f.home,
        away: f.away,
        homeLogo: f.homeLogo,
        awayLogo: f.awayLogo,
        prediction,
        odds,
        analysis: vip ? clip(p.analysis, 900) : '',
        confidence: Math.min(5, Math.max(1, Math.round(Number(p.confidence) || 3))),
        alternative: vip ? clip(p.alternative, 80) : '',
      });
    }
    if (list.length) byCategory.set(c.category, list);
  }
  return CATEGORIES.filter((cat) => byCategory.has(cat)).map((category) => {
    const matches = byCategory.get(category);
    const totalOdds = Math.round(matches.reduce((p, m) => p * m.odds, 1) * 100) / 100;
    return { category, vip: VIP_CATEGORIES.includes(category), totalOdds, matches };
  });
}

// ------------------------------------------------------------ logos & drapeaux

/** Drapeau emoji d'un code pays (fr → 🇫🇷, gb-eng → drapeau anglais). */
export function flagEmoji(code) {
  const c = String(code || '').toLowerCase();
  const subdivisions = { 'gb-eng': 'gbeng', 'gb-sct': 'gbsct', 'gb-wls': 'gbwls' };
  if (subdivisions[c]) {
    const tag = [...subdivisions[c]].map((ch) => String.fromCodePoint(0xe0000 + ch.charCodeAt(0))).join('');
    return `\u{1F3F4}${tag}\u{E007F}`;
  }
  if (c === 'eu') return '🇪🇺';
  if (!/^[a-z]{2}$/.test(c) || c === 'un') return '🌍';
  return [...c.toUpperCase()].map((ch) => String.fromCodePoint(0x1f1a5 + ch.charCodeAt(0))).join('');
}

/** Image du drapeau (flagcdn.com) — affichée si la compétition n'a pas de logo. */
export function flagImage(code) {
  const c = String(code || '').toLowerCase();
  return /^([a-z]{2}|gb-(eng|sct|wls))$/.test(c) && c !== 'un' ? `https://flagcdn.com/w80/${c}.png` : '';
}

// ------------------------------------------------------------ Wikipédia (secours)

const WIKI_UA = 'N23Pronos/1.0 (https://n23-pronos.vercel.app)';

const STOP = new Set(['football', 'club', 'league', 'ligue', 'the', 'des', 'les', 'and', 'sports', 'sport']);
const words = (s) => String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
  .split(/[^a-z0-9]+/).filter((w) => w.length >= 3);

/** La page et l'image trouvées correspondent-elles vraiment au nom cherché ? */
export function looksLikeLogo(name, title, imageUrl) {
  const all = words(name);
  const wanted = all.filter((w) => !STOP.has(w));
  const key = wanted.length ? wanted : all;
  const t = words(title).join(' ');
  const hits = key.filter((w) => t.includes(w)).length;
  if (key.length && hits * 2 < key.length) return false;
  const file = decodeURIComponent(String(imageUrl).split('/').pop() || '').toLowerCase();
  return /logo|crest|badge|emblem|escudo|ecusson|wappen|\.svg/.test(file)
    || key.some((w) => file.normalize('NFD').replace(/[\u0300-\u036f]/g, '').includes(w));
}

/** Logo trouvé sur Wikipédia (anglais puis français), ou ''. */
export async function wikiLogo(name, { league = false } = {}) {
  const q = String(name || '').trim();
  if (!q) return '';
  for (const lang of ['en', 'fr']) {
    const params = new URLSearchParams({
      action: 'query', format: 'json', generator: 'search',
      gsrsearch: `${q} ${league ? 'football league' : 'football club'}`, gsrlimit: '1',
      prop: 'pageimages', piprop: 'thumbnail', pithumbsize: '250', pilicense: 'any',
    });
    try {
      const res = await fetch(`https://${lang}.wikipedia.org/w/api.php?${params}`, {
        headers: { 'User-Agent': WIKI_UA },
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) continue;
      const data = await res.json();
      const page = Object.values(data?.query?.pages ?? {})[0];
      const src = page?.thumbnail?.source?.split('?')[0];
      if (src && looksLikeLogo(q, page.title, src)) return src;
    } catch {
      // essaie la langue suivante
    }
  }
  return '';
}

/** Complète les logos manquants (équipes, compétitions) avec Wikipédia. */
export async function fillMissingLogos(coupons) {
  const cache = new Map();
  const find = (name, league) => {
    const key = `${league ? 'L' : 'T'}:${name}`;
    if (!cache.has(key)) cache.set(key, wikiLogo(name, { league }));
    return cache.get(key);
  };
  for (const c of coupons) {
    for (const m of c.matches) {
      if (!m.homeLogo) m.homeLogo = await find(m.home, false);
      if (!m.awayLogo) m.awayLogo = await find(m.away, false);
      if (!m.leagueLogo) m.leagueLogo = await find(m.league, true);
    }
  }
  return coupons;
}
