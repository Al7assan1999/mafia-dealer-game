// 1.7.0 (Sprint 24, docs/sprint-24-prd.md): the points rating and the performance points (his §5–§9, §12.5). The
// scripted games and every seat's performance are saved to fixtures/records-s24.json: the Dart engine must agree.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import {
  BASE, createGame, DEFAULT_RULES, mvp, nightOptions, perf, PERF, RATING, ratingChange, replay, roundChange, seasonOf, seeded, sizeX,
  startRecord, step, tierOf, total, type Action, type GameRecord, type GameState, type Mode, type RateRole, type Role, type Rules,
} from '../src/index.ts';

const FILE = new URL('../fixtures/records-s24.json', import.meta.url), games: { rec: GameRecord; perf: number[] }[] = [];
const M = 'mafia', D = 'doctor', T = 'detective', C = 'citizen', J = 'jester', K = 'killer', Y = 'mayor', W = 'watcher', S = 'sniper', B = 'bodyguard';

function deal(roles: Role[], mode: Mode, seats: { framer?: number; silencer?: number } = {}, rules: Partial<Rules> = { reveal: false }) {
  const names = roles.map((_, i) => 'P' + (i + 1)), mafia = roles.filter(r => r === M).length;
  const c = createGame({ names, counts: { mafia, doctor: 1, detective: roles.includes(T) ? 1 : 0 }, rules: { ...DEFAULT_RULES, ...rules }, mode }, seeded(1));
  assert.ok(c.ok, !c.ok ? c.error : '');
  let s: GameState = { ...c.state, roles: [...roles], sheikh: 0, ...(seats.framer !== undefined ? { framer: seats.framer } : {}),
    ...(seats.silencer !== undefined ? { silencer: seats.silencer } : {}) }, now = 1_000_000;
  const rec = startRecord(s);
  const go = (a: Action) => { const r = step(rec, s, a, { rng: seeded(1), now: now += 1000 }); assert.ok(r.ok, `${a.t} ${'seat' in a ? a.seat : ''}: ${!r.ok && r.error}`); s = r.state; };
  const night = (picks: Record<number, number | 'skip'>, extra: Record<number, object> = {}) => {
    for (const [i, a] of s.alive.entries()) {
      if (!a || s.phase !== 'night' || s.night.done[i]) continue;
      const o = nightOptions(s, i);
      go({ t: 'night', seat: i, choice: picks[i] ?? (o.key === 'none' ? null : o.opts.find(x => !x.disabled)!.seat), ...(extra[i] ?? {}) });
    }
  };
  const vote = (votes: Record<number, number | 'none'>) => {
    go({ t: 'startDay' }); go({ t: 'startVote', open: false });
    for (const [i, a] of s.alive.entries()) if (a && s.phase === 'vote' && s.vote!.votes[i] === undefined) go({ t: 'vote', seat: i, choice: votes[i] ?? 'none', id: s.vote!.id });
    if (s.phase === 'verdict' && !s.hunt) go({ t: 'nextNight' });
  };
  go({ t: 'begin' });
  const done = () => { const p = perf({ winner: s.winner!, roles: s.roles, alive: s.alive, stats: s.stats, sheikh: s.sheikh }); games.push({ rec, perf: p.map(total) }); return p; };
  return { get s() { return s; }, go, night, vote, done };
}

test('§5: every role\'s win and loss (his values, with P2 and Q2), and the result types', () => {
  const want: Record<RateRole, [number, number]> = { citizen: [11, -15], doctor: [14, -15], detective: [16, -15], mayor: [16, -18], bodyguard: [16, -15],
    hunter: [14, -15], cupid: [14, -15], sniper: [16, -15], watcher: [14, -15], mafia: [19, -12], godfather: [21, -12], framer: [18, -12],
    silencer: [18, -12], jester: [40, -20], killer: [45, -20] };
  for (const [r, [w, l]] of Object.entries(want) as [RateRole, [number, number]][]) {
    assert.deepEqual(BASE[r], { win: w, loss: l }, r);
    assert.equal(ratingChange(r, 'win', 5, false, false).change, w); assert.equal(ratingChange(r, 'loss', 5, false, false).change, l);
  }
  assert.equal(ratingChange('mafia', 'draw', 12, true, true).change, 0, 'Q5: a draw is 0, no MVP');
});

test('§6: each size band; §7.3 placement; §7.2 leaving; §9.3 the MVP; Q15 the one rounding', () => {
  assert.deepEqual([4, 6, 7, 10, 11, 15, 16, 20].map(sizeX), [1, 1, 1.25, 1.25, 1.5, 1.5, 1.75, 1.75]);
  assert.equal(ratingChange('citizen', 'win', 4, false, false).change, 11);
  assert.equal(ratingChange('mafia', 'win', 20, false, false).change, 33, '19 × 1.75 = 33.25 -> 33');
  assert.equal(ratingChange('citizen', 'loss', 9, false, false).change, -19, '−15 × 1.25 = −18.75 -> −19');
  assert.equal(ratingChange('citizen', 'loss', 12, true, false).change, -34, '−15 × 1.5 × 1.5 = −33.75 -> −34');
  assert.deepEqual(ratingChange('doctor', 'win', 8, true, true), { role: 'doctor', result: 'win', base: 14, size: 1.25, place: 1.5, mvp: 5, change: 26 + 5 });
  assert.deepEqual(ratingChange('godfather', 'left', 20, true, false), { role: 'godfather', result: 'left', base: -20, size: 1, place: 1, mvp: 0, change: -20 }, '−20, nothing else');
  assert.deepEqual([roundChange(52.5), roundChange(-17.5), roundChange(0.4), roundChange(-0.4)], [53, -18, 0, 0]);
});

test('§8.2 tiers; §8.3 the season a game ends in (UTC); the thresholds', () => {
  assert.deepEqual([999, 1000, 1199, 1200, 1399, 1400, 1599, 1600, 2500].map(tierOf), ['bronze', 'silver', 'silver', 'gold', 'gold', 'platinum', 'platinum', 'master', 'master']);
  assert.equal(seasonOf(Date.UTC(2026, 11, 31, 20, 59)), '2026-12', '23:59 Gulf time'); assert.equal(seasonOf(Date.UTC(2026, 11, 31, 21, 1)), '2027-01', '00:01 Gulf time (his Q23)');
  assert.deepEqual([RATING.start, RATING.boardGames, RATING.bestRoleGames, RATING.bestPlayerGames, RATING.placementGames], [1000, 10, 5, 10, 10]);
});

test('§9 in play: a Mafia kill, the Godfather\'s decisive vote, the Detective, the Doctor, a Citizen\'s right vote and survival', () => {
  // Classic, 7: 0 Godfather, 1 Mafia, 2 Doctor, 3 Detective, 4-6 Citizens
  const g = deal([M, M, D, T, C, C, C], 'classic');
  g.night({ 0: 6, 1: 5, 2: 2, 3: 1 });             // split: the Godfather's pick (P7) wins (+3 decisive); the Detective finds the Mafia (+5)
  assert.deepEqual(g.s.stats.decisive, [0]); assert.deepEqual(g.s.stats.checks, [[3, 1, 'hit']]);
  g.vote({ 0: 3, 1: 3, 2: 1, 3: 1, 4: 1, 5: 1 });  // P2 (Mafia) out: four right votes
  g.night({ 0: 4, 2: 4, 3: 0 });                   // the Doctor saves P5 (+4); the Detective checks the Godfather: no deduction
  g.vote({ 0: 2, 2: 0, 3: 0, 4: 0, 5: 0 });        // the Godfather out: the town wins
  assert.equal(g.s.winner, 'citizens');
  const p = g.done().map(total);
  assert.deepEqual(p, [6 + 3, 0, 8 + 3 + 4, 8 + 3 + 5, 8 + 3, 8 + 3, 0], 'Godfather: the kill and the decisive vote; P2 voted for another player: no kill; every town player two right votes and alive; Doctor +4 a save; Detective +5 a find (the Godfather check costs nothing)');
  assert.deepEqual(mvp({ winner: 'citizens', roles: g.s.roles, alive: g.s.alive, stats: g.s.stats, sheikh: 0 })?.seat, 3, '§9.2: the most points on the winning side');
});

test('§9.1 the Framer exception; the Framer +6 when his framed Citizen is voted out; the Silencer; §9 the Jester\'s cap; the MVP only from the winners', () => {
  // Shadows, 8 (Reveal off): 0 Godfather, 1 Framer, 2 Doctor, 3 Detective, 4 Watcher, 5 Sniper, 6-7 Citizens
  const g = deal([M, M, D, T, W, S, C, C], 'shadows', { framer: 1 });
  g.night({ 0: 2, 1: 2, 2: 2, 3: 6 }, { 1: { frame: 6 } });  // P7 framed and checked: "Mafia", no −2
  assert.deepEqual(g.s.stats.checks, [[3, 6, 'framed']]);
  g.vote({ 0: 6, 1: 6, 2: 6, 3: 6, 4: 6, 5: 6, 7: 6 });  // the framed Citizen is voted out: the Framer +6
  assert.deepEqual(g.s.stats.framedOut, [[1, 6]]);
  const p = g.done();
  assert.deepEqual(p[3], [{ k: 'alive', n: 1, pts: 3 }], 'the framed check cost the Detective nothing');
  assert.deepEqual(p[1], [{ k: 'alive', n: 1, pts: 3 }, { k: 'framed', n: 1, pts: 6 }]);
  // the Jester: +2 a vote, at most +10; +20 voted out
  const st = { first: null, kills: [], outs: [], saves: [], caught: [], jesterVotes: [[1, 3], [1, 4]] as [number, number][] };
  assert.deepEqual(perf({ winner: 'mafia', roles: [M, J, C, C], alive: [true, false, false, true], stats: st })[1], [{ k: 'jesterVotes', n: 7, pts: 10 }], 'cap +10');
  assert.equal(total(perf({ winner: 'jester', roles: [M, J, C, C], alive: [true, false, true, true], stats: { ...st, jesterVotes: [[1, 2]] } })[1]), 4 + 20);
  // the Silencer: +4 for a Detective, Doctor or Mayor, +2 anyone else; the Serial Killer +6 a kill; a Mayor's votes before revealing don't count
  const s2 = { first: null, kills: [], outs: [], saves: [], caught: [], silences: [[1, 2], [1, 4]] as [number, number][], skKills: [[3, 4]] as [number, number][] };
  const q = perf({ winner: 'killer', roles: [M, M, D, K, C], alive: [false, false, false, true, false], stats: s2, sheikh: 0 });
  assert.equal(total(q[1]), 4 + 2); assert.equal(total(q[3]), 6);
  // the MVP is never on the losing side, whatever its points
  const lose = { first: null, kills: [], outs: [], saves: [7, 7, 7], caught: [] };
  assert.equal(mvp({ winner: 'mafia', roles: [M, C, C, C, C, C, C, D], alive: [true, false, false, false, false, false, false, false], stats: lose })?.seat, 0);
  assert.equal(PERF.jesterVoteCap, 10);
});

test('the scripted games and every seat\'s performance replay in both engines (fixtures/records-s24.json; regenerate: UPDATE_FIXTURES=1)', () => {
  for (const { rec, perf: want } of games) {
    const r = replay(JSON.parse(JSON.stringify(rec)));
    assert.ok(r.ok);
    assert.deepEqual(perf({ winner: r.state.winner!, roles: r.state.roles, alive: r.state.alive, stats: r.state.stats, sheikh: r.state.sheikh }).map(total), want);
  }
  if (process.env.UPDATE_FIXTURES) writeFileSync(FILE, JSON.stringify(games) + '\n');
  assert.deepEqual(JSON.parse(readFileSync(FILE, 'utf8')), JSON.parse(JSON.stringify(games)));
});
