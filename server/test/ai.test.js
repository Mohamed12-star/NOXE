import test from 'node:test';
import assert from 'node:assert/strict';
import { buildCoupons, buildPrompt, flagEmoji, flagImage, loadFixtures, outputText } from '../lib/ai.js';
import { loadEspnToday, mergeFixtures } from '../lib/espn.js';

const fixtures = [
  { id: 1, league: 'Premier League', flagEmoji: 'E', leagueLogo: 'pl.png', kickoff: '15:00', home: 'Arsenal',
    away: 'Chelsea', homeLogo: 'a.svg', awayLogo: 'c.svg', homeStanding: '1e, 40 pts', awayStanding: '' },
  { id: 2, league: 'Ligue 1', flagEmoji: 'F', leagueLogo: 'l1.png', kickoff: '20:00', home: 'PSG',
    away: 'OM', homeLogo: 'p.svg', awayLogo: 'o.svg', homeStanding: '', awayStanding: '' },
];

test('buildCoupons prend équipes, heure et logos dans football-data', () => {
  const out = buildCoupons({
    coupons: [
      { category: 'COTE 2+', picks: [
        { matchId: 1, prediction: 'Plus de 2,5 buts', odds: 1.5, analysis: 'secret', confidence: 9, alternative: 'x' },
        { matchId: 2, prediction: 'Victoire domicile (1)', odds: 1.6, analysis: '', confidence: 3, alternative: '' },
        { matchId: 99, prediction: 'Match inventé', odds: 2, analysis: '', confidence: 3, alternative: '' },
        { matchId: 1, prediction: 'Doublon', odds: 2, analysis: '', confidence: 3, alternative: '' },
      ] },
      { category: 'INCONNUE', picks: [{ matchId: 1, prediction: 'p', odds: 2 }] },
      { category: 'COTE 1,5+ VIP', picks: [
        { matchId: 2, prediction: 'Double chance 1X', odds: 1.2, analysis: 'Analyse VIP', confidence: 4, alternative: '1X' },
      ] },
    ],
  }, fixtures);
  assert.equal(out.length, 2);
  assert.equal(out[0].category, 'COTE 2+');
  assert.equal(out[0].matches.length, 2, 'match inventé et doublon écartés');
  assert.equal(out[0].totalOdds, 2.4);
  assert.equal(out[0].matches[0].home, 'Arsenal');
  assert.equal(out[0].matches[0].homeLogo, 'a.svg');
  assert.equal(out[0].matches[0].kickoff, '15:00');
  assert.equal(out[0].matches[0].analysis, '', "pas d'analyse en gratuit");
  assert.equal(out[0].matches[0].confidence, 5);
  assert.equal(out[1].vip, true);
  assert.equal(out[1].matches[0].analysis, 'Analyse VIP');
});

test('drapeaux', () => {
  assert.equal(flagEmoji('fr'), '🇫🇷');
  assert.equal(flagEmoji('gb-eng'), '🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}');
  assert.equal(flagEmoji('??'), '🌍');
  assert.equal(flagImage('ci'), 'https://flagcdn.com/w80/ci.png');
  assert.equal(flagImage('un'), '');
});

test('outputText lit le texte de la réponse OpenAI', () => {
  const r = { output: [{ type: 'reasoning' }, { type: 'message', content: [{ type: 'output_text', text: '{"coupons":[]}' }] }] };
  assert.equal(outputText(r), '{"coupons":[]}');
});

test('le prompt liste les matchs, les classements et les consignes', () => {
  const { user } = buildPrompt({ now: new Date('2026-12-24T10:30:00Z'), fixtures, bets: 'Plus de 1,5 buts', instructions: 'Pas de Ligue 1' });
  assert.match(user, /2026-12-24/);
  assert.match(user, /id 1 \| 15:00 GMT \| Premier League \| Arsenal - Chelsea/);
  assert.match(user, /Arsenal : 1e, 40 pts/);
  assert.match(user, /Pas de Ligue 1/);
  assert.match(user, /COTE 50\+ VIP/);
});

test('looksLikeLogo écarte les mauvaises images Wikipédia', async () => {
  const { looksLikeLogo } = await import('../lib/ai.js');
  assert.equal(looksLikeLogo('Arsenal', 'Arsenal F.C.', 'https://x/250px-Arsenal_FC.svg.png'), true);
  assert.equal(looksLikeLogo('Man City', 'Manchester City F.C.', 'https://x/Manchester_City_FC_badge.svg.png'), true);
  assert.equal(looksLikeLogo('ASEC Mimosas', 'ASEC Mimosas', 'https://x/250px-ASEC_Mimosas.png'), true);
  assert.equal(looksLikeLogo('Africa Sports', 'Africa Sports National', 'https://x/250px-Clube.JPG'), false);
  assert.equal(looksLikeLogo("Ligue 1 Côte d'Ivoire", 'Ligue 1', 'https://x/Logo_Ligue_1.svg.png'), false);
  assert.equal(looksLikeLogo('Premier League', 'Premier League', 'https://x/Premier_League_Logo.svg.png'), true);
});

test('catégories choisies : prompt, schéma et coupons limités', async () => {
  const { pickCategories, responseSchema } = await import('../lib/ai.js');
  assert.deepEqual(pickCategories(['COTE 2+ VIP', 'inconnue', 'COTE 1,5+']), ['COTE 1,5+', 'COTE 2+ VIP']);
  assert.equal(pickCategories([]).length, 7);
  assert.equal(pickCategories(undefined).length, 7);
  const cats = ['COTE 2+ VIP'];
  const { user } = buildPrompt({ fixtures, bets: 'x', instructions: '', categories: cats });
  assert.match(user, /COTE 2\+ VIP/);
  assert.doesNotMatch(user, /"COTE 1,5\+"/);
  assert.doesNotMatch(user, /Gratuit —/);
  assert.deepEqual(responseSchema(cats).properties.coupons.items.properties.category.enum, cats);
  const out = buildCoupons({
    coupons: [
      { category: 'COTE 1,5+', picks: [{ matchId: 1, prediction: 'Plus de 1,5 buts', odds: 1.3, analysis: '', confidence: 4, alternative: '' }] },
      { category: 'COTE 2+ VIP', picks: [{ matchId: 1, prediction: 'Corners (match) : plus de 8,5', odds: 1.6, analysis: 'a', confidence: 3, alternative: 'b' }] },
    ],
  }, fixtures, cats);
  assert.deepEqual(out.map((c) => c.category), ['COTE 2+ VIP']);
});

test('les nouveaux paris (corners, cartons, 12 + BTTS) complètent une liste enregistrée', async () => {
  const { mergeExtraBets, EXTRA_BETS, DEFAULT_BETS } = await import('../lib/ai.js');
  const merged = mergeExtraBets('Plus de 1,5 buts\nCartons : plus de 3,5');
  const lines = merged.split('\n');
  assert.equal(lines[0], 'Plus de 1,5 buts');
  assert.equal(lines.filter((l) => l === 'Cartons : plus de 3,5').length, 1);
  for (const b of EXTRA_BETS) assert.ok(lines.includes(b));
  assert.match(DEFAULT_BETS, /Corners 1re mi-temps/);
  assert.match(DEFAULT_BETS, /Double chance 12 \+ les deux équipes marquent/);
});

test('montante : un seul coupon, au jour et à la cote visée, analyses gardées', async () => {
  const { pickMontante, draftCategories, montanteCategory } = await import('../lib/ai.js');
  assert.equal(pickMontante({ day: 0, target: 1.5 }), null);
  assert.equal(pickMontante({ day: 3, target: 9 }), null);
  const m = pickMontante({ day: 3, target: '1,5' });
  assert.deepEqual(m, { day: 3, target: 1.5, challenge: 'recent', category: 'MONTANT-recent-J3' });
  assert.equal(montanteCategory(2, 'history'), 'MONTANT-history-J2');
  assert.deepEqual(draftCategories({ montante: { day: 3, target: 2 }, categories: ['COTE 2+'] }), ['MONTANT-recent-J3']);
  assert.deepEqual(draftCategories({ categories: ['COTE 2+'] }), ['COTE 2+']);

  const fixtures = [{ id: 1, day: '2026-12-27', kickoff: '15:00', league: 'L', home: 'A', away: 'B' }];
  const { user } = buildPrompt({ fixtures, categories: [m.category], montante: m });
  assert.match(user, /MONTANTE — JOUR 3/);
  assert.match(user, /1,50/);
  assert.doesNotMatch(user, /CATÉGORIES À REMPLIR/);
  assert.match(user, /MÉTHODE D'ANALYSE/);

  const out = buildCoupons({ coupons: [
    { category: 'MONTANT-recent-J3', picks: [{ matchId: 1, prediction: 'Plus de 1,5 buts', odds: 1.5, analysis: 'Solide.', confidence: 5, alternative: 'Double chance 1X' }] },
    { category: 'COTE 2+', picks: [{ matchId: 1, prediction: 'X', odds: 2, analysis: '', confidence: 3, alternative: '' }] },
  ] }, fixtures, [m.category]);
  assert.equal(out.length, 1);
  assert.equal(out[0].category, 'MONTANT-recent-J3');
  assert.equal(out[0].vip, true);
  assert.equal(out[0].matches[0].analysis, 'Solide.');
});

test('nouveaux paris et bilans domicile / extérieur dans la consigne', async () => {
  const { DEFAULT_BETS, BETS_VERSION, mergeExtraBets } = await import('../lib/ai.js');
  assert.equal(BETS_VERSION, 3);
  for (const b of ['Au moins une équipe marque plus de 1,5 buts', 'Plus de 1,5 buts + les deux équipes marquent',
    'Victoire domicile (1) + les deux équipes marquent', "L'équipe à domicile gagne au moins une mi-temps"]) {
    assert.ok(DEFAULT_BETS.includes(b), b);
    assert.ok(mergeExtraBets('Match nul (X)').includes(b), b);
  }
  const fixtures = [{ id: 1, day: '2026-12-27', kickoff: '15:00', league: 'L', home: 'A', away: 'B',
    homeStanding: '1e/20', awayStanding: '18e/20', homeAtHome: '8 matchs, 7V', awayAway: '8 matchs, 1V' }];
  const { user } = buildPrompt({ fixtures, categories: ['COTE 50+ VIP'] });
  assert.match(user, /A à domicile : 8 matchs, 7V/);
  assert.match(user, /B à l'extérieur : 8 matchs, 1V/);
  assert.match(user, /8 à 12 matchs/);
});

test('loadFixtures : todayOnly garde seulement les matchs du jour', async () => {
  const m = (id, utcDate) => ({ id, utcDate, status: 'TIMED', competition: { code: 'PL', name: 'PL' },
    homeTeam: { id: id * 10, shortName: `H${id}` }, awayTeam: { id: id * 10 + 1, shortName: `A${id}` } });
  const real = globalThis.fetch;
  globalThis.fetch = async (url) => new Response(JSON.stringify(String(url).includes('/matches')
    ? { matches: [m(3, '2026-12-28T15:00:00Z'), m(4, '2026-12-29T15:00:00Z')] } : { standings: [] }), { status: 200 });
  try {
    const now = new Date('2026-12-27T10:00:00Z');
    assert.deepEqual((await loadFixtures('k', now)).map((f) => f.id), [3]);
    assert.deepEqual(await loadFixtures('k', now, { todayOnly: true }), []);
  } finally {
    globalThis.fetch = real;
  }
});

test('loadEspnToday et mergeFixtures : matchs du jour de tous les championnats, sans doublon', async () => {
  const ev = (id, date, state, home, away) => ({ id: String(id), date, status: { type: { state } },
    competitions: [{ competitors: [
      { homeAway: 'home', form: 'WWDLW', records: [{ type: 'total', summary: '6-7-4' }],
        team: { shortDisplayName: home, logo: `${home}.png` } },
      { homeAway: 'away', team: { shortDisplayName: away, logo: `${away}.png` } }] }] });
  const boards = {
    'eng.1': { leagues: [{ name: 'English Premier League', logos: [{ href: 'pl.png' }] }],
      events: [ev(1, '2026-12-27T15:00Z', 'pre', 'Arsenal', 'Chelsea'), ev(2, '2026-12-27T09:00Z', 'post', 'A', 'B')] },
    'ksa.1': { leagues: [{ name: 'Saudi Pro League' }],
      events: [ev(3, '2026-12-27T17:00Z', 'pre', 'Al Nassr', 'Al Hilal'), ev(4, '2026-12-28T17:00Z', 'pre', 'X', 'Y')] },
  };
  const fetchImpl = async (url) => {
    const slug = String(url).split('/soccer/')[1].split('/')[0];
    return new Response(JSON.stringify(boards[slug] ?? {}), { status: 200 });
  };
  const espn = await loadEspnToday(new Date('2026-12-27T10:00:00Z'), { fetchImpl, leagues: ['eng.1', 'ksa.1'] });
  assert.deepEqual(espn.map((f) => f.id), [1, 3]);
  assert.equal(espn[0].league, 'English Premier League');
  assert.equal(espn[0].homeStanding, '17 matchs, 6V 7N 4D, 25 pts, forme VVNDV');
  const fd = [{ id: 99, kickoff: '15:00', home: 'Arsenal FC', away: 'Chelsea FC', league: 'Premier League' }];
  const merged = mergeFixtures(fd, espn);
  assert.deepEqual(merged.map((f) => f.id), [99, 3]);
  assert.equal('utc' in merged[1], false);
});
