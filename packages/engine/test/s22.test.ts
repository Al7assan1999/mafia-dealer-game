// 1.5.0 (Sprint 22, his rulings T6-T7 and E-A1-E-A6): the MVP by points from the winning side. 1.7.0 (Sprint 24): the
// points are his §9 performance points (rating.ts), so the values below are §9's; the games are the same. Each scripted game and
// its MVP is saved to fixtures/records-s22.json: the Dart engine replays it and must name the same player.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { createGame, DEFAULT_RULES, mvp, nightOptions, perf, replay, seeded, startRecord, step, type Action, type GameRecord, type GameState, type Mode, type Role, type Rules } from '../src/index.ts';

const FILE = new URL('../fixtures/records-s22.json', import.meta.url), games: { rec: GameRecord; mvp: ReturnType<typeof mvp> }[] = [];
const M = 'mafia', D = 'doctor', T = 'detective', C = 'citizen', Y = 'mayor', H = 'hunter', J = 'jester', S = 'sniper';

/** A recorded game with exactly these roles (the mode's deck), the Godfather at seat 0, in night 1. */
function deal(roles: Role[], mode: Mode = 'classic', rules: Partial<Rules> = { reveal: false }) {
  const names = roles.map((_, i) => 'P' + (i + 1)), mafia = roles.filter(r => r === M).length;
  const c = createGame({ names, counts: { mafia, doctor: 1, detective: roles.includes(T) ? 1 : 0 }, rules: { ...DEFAULT_RULES, ...rules }, mode }, seeded(1));
  assert.ok(c.ok, !c.ok ? c.error : '');
  assert.equal([...c.state.roles].sort().join(), [...roles].sort().join(), 'the scripted roles are the deck this mode deals');
  let s: GameState = { ...c.state, roles: [...roles], sheikh: 0 }, now = 1_000_000;
  const rec = startRecord(s);
  const go = (a: Action) => { const r = step(rec, s, a, { rng: seeded(1), now: now += 1000 }); assert.ok(r.ok, `${a.t}: ${!r.ok && r.error}`); s = r.state; };
  /** picks[seat] = a seat or 'skip'; others: their first option */
  const night = (picks: Record<number, number | 'skip'>) => {
    for (const [i, a] of s.alive.entries()) {
      if (!a || s.phase !== 'night' || s.night.done[i]) continue;
      const o = nightOptions(s, i);
      go({ t: 'night', seat: i, choice: picks[i] ?? (o.key === 'none' ? null : o.opts.find(x => !x.disabled)!.seat) });
    }
  };
  /** the vote: votes[seat] = who each living player votes for (every one of them: a missing vote would count as a skip) */
  const vote = (votes: Record<number, number>) => {
    go({ t: 'startDay' }); go({ t: 'startVote', open: false });
    for (const [i, a] of s.alive.entries()) if (a && s.phase === 'vote' && s.vote!.votes[i] === undefined) {
      assert.ok(votes[i] !== undefined, `seat ${i} must vote`);
      go({ t: 'vote', seat: i, choice: votes[i], id: s.vote!.id });
    }
    if (s.phase === 'verdict' && !s.hunt) go({ t: 'nextNight' });
  };
  go({ t: 'begin' });
  const best = () => { const b = mvp({ winner: s.winner!, roles: s.roles, alive: s.alive, stats: s.stats, sheikh: s.sheikh }); games.push({ rec, mvp: b }); return b; };
  return { get s() { return s; }, go, night, vote, best };
}

test('a Citizen can be the MVP by voting right (§9: +4 for each Mafia voted out, +3 alive)', () => {
  // 0-1 Mafia, 2 Doctor, 3 Detective, 4-6 Citizens
  const g = deal([M, M, D, T, C, C, C]);
  g.night({ 0: 6, 1: 6, 2: 2, 3: 4 });                             // P7 dies; the Detective checks a Citizen
  g.vote({ 0: 3, 1: 0, 2: 3, 3: 5, 4: 0, 5: 0 });                  // the Godfather out (3 votes): P2, P5 and P6 were right
  g.night({ 1: 5, 2: 2, 3: 2 });                                   // P6 dies
  g.vote({ 1: 2, 2: 1, 3: 1, 4: 1 });                              // the last Mafia out: the town wins
  assert.equal(g.s.winner, 'citizens');
  // P5: two right votes and alive = 11; the Detective checked two of the town (−4); the Doctor saved nobody
  assert.deepEqual(g.best(), { seat: 4, why: 'points', n: 11, parts: [{ k: 'votes', n: 2, pts: 8 }, { k: 'alive', n: 1, pts: 3 }] });
});

test('seat order only breaks a tie: points first, then fewer wrong votes (−1 each), then who stayed longest', () => {
  const st = { first: null, kills: [], outs: [], saves: [], caught: [] };
  // points: P4's right vote beats the lower seat P2
  assert.equal(mvp({ winner: 'citizens', roles: [M, C, C, C], alive: [false, true, true, true], stats: { ...st, votes: [[3, 0]] } })?.seat, 3);
  // equal points (alive, 3): P2 also voted out a Citizen (a wrong vote), P3 didn't: P3
  assert.equal(mvp({ winner: 'citizens', roles: [M, C, C, C], alive: [false, true, true, false], stats: { ...st, votes: [[1, 3]] } })?.seat, 2);
  // nobody scored and nobody is left: the one who left last
  assert.deepEqual(mvp({ winner: 'citizens', roles: [M, C, C], alive: [false, false, false], stats: { ...st, order: [1, 2, 0] } }), { seat: 2, why: 'last' });
});

test('a Mafia win: the kills that landed (§9: +5 each, the Godfather +6; a Mafia alive +3); a removed player is never the MVP', () => {
  const g = deal([M, M, D, C, C, C]);                              // 0 Godfather, 1 Mafia, 2 Doctor, 3-5 Citizens
  g.night({ 0: 3, 1: 3, 2: 2 });                                   // both vote P4: both +2
  g.go({ t: 'startDay' }); g.go({ t: 'decide', choice: 'none' }); g.go({ t: 'nextNight' });
  g.night({ 0: 4, 1: 4, 2: 2 });                                   // P5: both +2 again; 2 Mafia, 2 town: the Mafia win
  assert.equal(g.s.winner, 'mafia');
  assert.deepEqual(g.best(), { seat: 1, why: 'points', n: 13, parts: [{ k: 'hits', n: 2, pts: 10 }, { k: 'alive', n: 1, pts: 3 }] }, 'the Mafia (13) over the Godfather (12: nothing for being alive)');
  const st = { first: null, kills: [], outs: [], saves: [], caught: [], hits: [[1, 2], [1, 3], [0, 3]] as [number, number][] };
  assert.equal(mvp({ winner: 'mafia', roles: [M, M, C, C], alive: [true, false, false, false], stats: st })?.seat, 1, 'more kills, even dead');
  assert.equal(mvp({ winner: 'mafia', roles: [M, M, C, C], alive: [true, false, false, false], stats: { ...st, removed: [1] } })?.seat, 0, 'but not if removed');
});

test('§9: a revealed Mayor +4 a right vote; the Hunter +7 for any player he takes; a Jester win stays his', () => {
  // Avenger, 7: 0-1 Mafia, 2 Doctor, 3 Detective, 4 Hunter, 5 Mayor, 6 Citizen
  const g = deal([M, M, D, T, H, Y, C], 'avenger');
  g.night({ 0: 6, 1: 6, 2: 2, 3: 4 });                             // P7 dies
  g.go({ t: 'startDay' }); g.go({ t: 'reveal', seat: 5 });
  g.go({ t: 'startVote', open: false });
  for (const [i, v] of [[0, 3], [1, 3], [2, 1], [3, 1], [4, 1], [5, 1]] as const) g.go({ t: 'vote', seat: i, choice: v, id: g.s.vote!.id });
  g.go({ t: 'nextNight' });                                        // P2 (Mafia) out: four right votes
  g.night({ 0: 4, 2: 2, 3: 0 });                                   // the Hunter dies
  g.go({ t: 'hunt', seat: 4, choice: 3 });                         // and shoots the Detective (town)
  g.vote({ 0: 2, 2: 0, 5: 0 });                                    // the Godfather out: the town wins
  assert.equal(g.s.winner, 'citizens');
  // the Mayor: two right votes after revealing = 8 (no alive points: his own row); the Doctor: two right votes and alive = 11
  assert.deepEqual(perf({ winner: 'citizens', roles: g.s.roles, alive: g.s.alive, stats: g.s.stats, sheikh: 0 })[5], [{ k: 'mayorVotes', n: 2, pts: 8 }]);
  assert.deepEqual(g.best(), { seat: 2, why: 'points', n: 11, parts: [{ k: 'votes', n: 2, pts: 8 }, { k: 'alive', n: 1, pts: 3 }] });
  assert.deepEqual(g.s.stats.hunts, [[4, 3]]);
  assert.deepEqual(mvp({ winner: 'citizens', roles: [H, T, M], alive: [true, false, false], stats: { first: null, kills: [], outs: [], saves: [], caught: [], hunts: [[0, 1]] } }),
    { seat: 0, why: 'points', n: 10, parts: [{ k: 'alive', n: 1, pts: 3 }, { k: 'hunt', n: 1, pts: 7 }] }, '§9 counts any player he takes');
  const j = deal([M, D, J, C, C, C], 'jester');                    // 0 Mafia, 1 Doctor, 2 Jester, 3-5 Citizens
  j.night({ 0: 5, 1: 1 });
  j.vote({ 0: 2, 1: 2, 2: 0, 3: 2, 4: 2 });
  assert.equal(j.s.winner, 'jester');
  assert.deepEqual(j.best(), { seat: 2, why: 'jester' });
});

test("[Quin Q2] a vote is judged from the voter's side: a Mafia voting a town player out voted right, his own partner wrong", () => {
  const st = { first: null, kills: [], outs: [], saves: [], caught: [] };
  // P1 and P2 Mafia (the Mafia won), each with one kill that landed; P1 pushed a Citizen out, P2 voted out his partner
  const b = mvp({ winner: 'mafia', roles: [M, M, C, C], alive: [true, true, false, false], stats: { ...st, hits: [[0, 2], [1, 3]], votes: [[0, 2], [1, 1]] } });
  assert.deepEqual(b, { seat: 0, why: 'points', n: 8, parts: [{ k: 'hits', n: 1, pts: 5 }, { k: 'alive', n: 1, pts: 3 }] }, 'equal points: the partner who voted out his own Mafia loses the tie');
});

test('§9: a Bodyguard +7 for a hit taken for the town, nothing for covering the Mafia ([Quin Q8]); the Sniper has no row of his own', () => {
  const st = { first: null, kills: [], outs: [], saves: [], caught: [] };
  // the Sniper (0) aimed at the Mafia (2); the Bodyguard (1) covering the Mafia took the bullet: no points; the Sniper and the
  // Citizen, alive (+3 each): the lower seat
  const b = mvp({ winner: 'citizens', roles: [S, 'bodyguard', M, C], alive: [true, false, false, true], stats: { ...st, shots: [[0, 1]], aims: [[0, 2]], guards: [[1, 2]] } });
  assert.deepEqual(b, { seat: 0, why: 'points', n: 3, parts: [{ k: 'alive', n: 1, pts: 3 }] });
  const t = mvp({ winner: 'citizens', roles: [S, 'bodyguard', M, C], alive: [true, false, false, true], stats: { ...st, guards: [[1, 3]] } });
  assert.deepEqual(t, { seat: 1, why: 'points', n: 7, parts: [{ k: 'guards', n: 1, pts: 7 }] }, 'a hit taken for the Citizen');
});

test("E-A2, E-A3: a framed Citizen read \"Mafia\" is no catch; a Doctor who saves himself saved the night's target", () => {
  // Shadows, 8: 0 the Godfather, 1 the Framer, 2 Doctor, 3 Detective, 4 Watcher, 5 Sniper, 6-7 Citizens
  const g = deal([M, M, D, T, 'watcher', S, C, C], 'shadows');
  g.go({ t: 'night', seat: 0, choice: 2 });
  g.go({ t: 'night', seat: 1, choice: 2, frame: 6 });          // the Framer frames P7
  g.go({ t: 'night', seat: 2, choice: 2 });                    // the Doctor protects himself: the kill was his
  g.go({ t: 'night', seat: 3, choice: 6 });                    // the Detective checks P7: "Mafia"
  for (const i of [4, 5, 6, 7]) g.go({ t: 'night', seat: i, choice: 0 });
  assert.equal(g.s.alive[2], true);
  assert.deepEqual(g.s.stats.caught, [], 'the framed Citizen read "Mafia": no catch');
  assert.deepEqual(g.s.stats.saves, [2], 'the Doctor saved himself from the kill: a save (+3)');
});

test('a game without its record keeps only its stats: the MVP comes from what they hold (no checks: alive only)', () => {
  // the old catch is no check: the Detective and the Citizen are both alive (+3), the lower seat
  assert.deepEqual(mvp({ winner: 'citizens', roles: [T, M, C], alive: [true, false, true], stats: { first: null, kills: [], outs: [1], saves: [], caught: [[0, 1]] } }),
    { seat: 0, why: 'points', n: 3, parts: [{ k: 'alive', n: 1, pts: 3 }] });
  assert.deepEqual(mvp({ winner: 'citizens', roles: [C, M, C], alive: [false, false, false], stats: { first: null, kills: [], outs: [], saves: [], caught: [] } }),
    { seat: 0, why: 'last' }, 'nobody scored, nobody left: the lower seat');
});

test('the scripted games and their MVPs replay in both engines (fixtures/records-s22.json; regenerate: UPDATE_FIXTURES=1)', () => {
  for (const { rec, mvp: b } of games) {
    const r = replay(JSON.parse(JSON.stringify(rec)));
    assert.ok(r.ok);
    assert.deepEqual(mvp({ winner: r.state.winner!, roles: r.state.roles, alive: r.state.alive, stats: r.state.stats, sheikh: r.state.sheikh }), b, 'a replay names the same MVP');
  }
  if (process.env.UPDATE_FIXTURES) writeFileSync(FILE, JSON.stringify(games) + '\n');
  assert.deepEqual(JSON.parse(readFileSync(FILE, 'utf8')), JSON.parse(JSON.stringify(games)));
  // [Quin Q5] the MVP of every saved test game (the Dart engine must name the same one): fixtures/mvp.json
  const all = ['records.json', 'records-roles.json', 'records-s18.json', 'records-s20.json', 'records-s21.json']
    .flatMap(f => (JSON.parse(readFileSync(new URL('../fixtures/' + f, import.meta.url), 'utf8')) as GameRecord[]).map((rec, i) => ({ f, i, rec })))
    .map(({ f, i, rec }) => {
      const r = replay(rec);
      assert.ok(r.ok, `${f} ${i}`);
      return { f, i, mvp: r.state.winner ? mvp({ winner: r.state.winner, roles: r.state.roles, alive: r.state.alive, stats: r.state.stats, sheikh: r.state.sheikh }) : null };
    });
  const MVP = new URL('../fixtures/mvp.json', import.meta.url);
  if (process.env.UPDATE_FIXTURES) writeFileSync(MVP, JSON.stringify(all) + '\n');
  assert.deepEqual(JSON.parse(readFileSync(MVP, 'utf8')), JSON.parse(JSON.stringify(all)));
});
