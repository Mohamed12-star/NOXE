// Matchs du jour de nombreux championnats, pris sur les tableaux de scores
// publics d'ESPN (sans clé, API non officielle) : complète football-data.org
// pour le COTE 50+, qui a besoin de beaucoup de matchs le même jour.

const BASE = 'https://site.api.espn.com/apis/site/v2/sports/soccer';

// Ordre = priorité quand il faut couper la liste.
export const ESPN_LEAGUES = [
  'eng.1', 'esp.1', 'ita.1', 'ger.1', 'fra.1', 'uefa.champions', 'uefa.europa', 'uefa.europa.conf',
  'caf.nations', 'caf.champions', 'caf.confed', 'fifa.worldq.caf',
  'por.1', 'ned.1', 'bel.1', 'tur.1', 'sco.1', 'ksa.1',
  'eng.2', 'esp.2', 'ita.2', 'ger.2', 'fra.2', 'eng.fa', 'eng.league_cup', 'esp.copa_del_rey',
  'ita.coppa_italia', 'ger.dfb_pokal', 'fra.coupe_de_france',
  'gre.1', 'sui.1', 'aut.1', 'den.1', 'nor.1', 'swe.1', 'rus.1', 'ned.2', 'sco.2',
  'eng.3', 'eng.4', 'eng.5', 'rsa.1', 'nga.1', 'afc.champions',
  'bra.1', 'arg.1', 'mex.1', 'usa.1', 'jpn.1', 'chn.1', 'aus.1', 'fifa.friendly',
];

const pad = (n) => String(n).padStart(2, '0');

async function getJson(url, fetchImpl) {
  try {
    const res = await fetchImpl(url, { signal: AbortSignal.timeout(8000) });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  }
}

/** Bilan ESPN « V-N-D » et forme (« WWDLW ») en texte pour l'IA. */
function standing(c) {
  const total = (c.records ?? []).find((r) => r.type === 'total')?.summary ?? '';
  const [w, d, l] = total.split('-').map(Number);
  const parts = [];
  if ([w, d, l].every(Number.isFinite)) parts.push(`${w + d + l} matchs, ${w}V ${d}N ${l}D, ${3 * w + d} pts`);
  if (c.form) parts.push(`forme ${c.form.replace(/W/g, 'V').replace(/D/g, 'N').replace(/L/g, 'D')}`);
  return parts.join(', ');
}

/** Matchs pas encore commencés aujourd'hui (GMT), au format de loadFixtures. */
export async function loadEspnToday(now = new Date(), { fetchImpl = fetch, leagues = ESPN_LEAGUES } = {}) {
  const today = now.toISOString().slice(0, 10);
  const date = today.replace(/-/g, '');
  const boards = await Promise.all(leagues.map((slug) => getJson(`${BASE}/${slug}/scoreboard?dates=${date}`, fetchImpl)));
  const seen = new Set();
  const out = [];
  for (const board of boards) {
    const league = board?.leagues?.[0];
    for (const e of board?.events ?? []) {
      const c = e.competitions?.[0];
      const home = c?.competitors?.find((t) => t.homeAway === 'home');
      const away = c?.competitors?.find((t) => t.homeAway === 'away');
      const id = Number(e.id);
      if (!home || !away || !Number.isFinite(id) || seen.has(id)) continue;
      if (e.status?.type?.state !== 'pre' || !e.date?.startsWith(today) || new Date(e.date) <= now) continue;
      seen.add(id);
      const d = new Date(e.date);
      out.push({
        day: today,
        id,
        competitionCode: '',
        league: league?.name ?? 'Football',
        leagueLogo: league?.logos?.[0]?.href ?? '',
        flagEmoji: '',
        kickoff: `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`,
        home: home.team?.shortDisplayName || home.team?.displayName || '',
        away: away.team?.shortDisplayName || away.team?.displayName || '',
        homeLogo: home.team?.logo ?? '',
        awayLogo: away.team?.logo ?? '',
        homeStanding: standing(home),
        awayStanding: standing(away),
        homeAtHome: '',
        awayAway: '',
        utc: e.date,
      });
    }
  }
  return out;
}

const words = (s) => String(s).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '')
  .split(/[^a-z0-9]+/).filter((w) => w.length >= 4 && !['city', 'united', 'club', 'real', 'sporting'].includes(w));

const same = (a, b) => {
  const wa = words(a);
  return words(b).some((w) => wa.includes(w));
};

/** football-data d'abord ; ESPN ajoute les matchs absents (même heure et même équipe = doublon). */
export function mergeFixtures(main, extra, max = 60) {
  const out = [...main];
  for (const f of extra) {
    if (out.length >= max) break;
    const dup = out.some((m) => m.kickoff === f.kickoff && (same(m.home, f.home) || same(m.away, f.away)));
    if (!dup) out.push(f);
  }
  return out.sort((a, b) => a.kickoff.localeCompare(b.kickoff)).map(({ utc, ...f }) => f);
}
