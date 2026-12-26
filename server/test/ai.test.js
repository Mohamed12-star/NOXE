import test from 'node:test';
import assert from 'node:assert/strict';
import { buildCoupons, buildPrompt, flagEmoji, flagImage, outputText } from '../lib/ai.js';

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
