// 1.6.0 (Sprint 23): All gets every role, the Serial Killer meets Cupid (E-B1–B11), the vote timer (C1) and the
// "the Mafia can win tonight" line (C2), docs/sprint-23-prd.md. Each scripted game is saved to fixtures/records-s23.json,
// which the Dart engine must replay to the same result.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import {
  apply, createGame, DEFAULT_RULES, hasFramer, hasSilencer, mafiaCanWinTonight, mafiaRange, modeCounts, nightOptions, replay, seeded, startRecord, step, viewFor,
  type Action, type GameRecord, type GameState, type Mode, type PublicView, type Role, type Rules, type SeatView,
} from '../src/index.ts';

const FILE = new URL('../fixtures/records-s23.json', import.meta.url), games: GameRecord[] = [];
const M = 'mafia', D = 'doctor', T = 'detective', C = 'citizen', B = 'bodyguard', J = 'jester', H = 'hunter', Y = 'mayor', W = 'watcher', K = 'killer', U = 'cupid';
const OFF = { reveal: false };

/** A recorded game with exactly these roles (the mode's deck), this Sheikh (and Framer, Silencer), in night 1. */
function deal(roles: Role[], mode: Mode, seats: { sheikh?: number; framer?: number; silencer?: number } = {}, rules: Partial<Rules> = OFF) {
  const names = roles.map((_, i) => 'P' + (i + 1)), mafia = roles.filter(r => r === M).length;
  const c = createGame({ names, counts: { mafia, doctor: 1, detective: 0 }, rules: { ...DEFAULT_RULES, ...rules }, mode }, seeded(1));
  assert.ok(c.ok, !c.ok ? c.error : '');
  const deck = (x: Role[]) => [...x].sort().join();
  assert.equal(deck(c.state.roles), deck(roles), 'the scripted roles are the deck this mode deals');
  let s: GameState = { ...c.state, roles: [...roles], sheikh: seats.sheikh ?? 0,
    ...(seats.framer !== undefined ? { framer: seats.framer } : {}), ...(seats.silencer !== undefined ? { silencer: seats.silencer } : {}) }, now = 1_000_000;
  const rec = startRecord(s);
  games.push(rec);
  const go = (a: Action) => { const r = step(rec, s, a, { rng: seeded(1), now: now += 1000 }); assert.ok(r.ok, `${a.t} ${'seat' in a ? a.seat : ''}: ${!r.ok && r.error}`); s = r.state; };
  const no = (a: Action, error: string) => { const r = apply(s, a, { rng: seeded(1), now }); assert.equal(r.ok ? 'ok' : r.error, error); };
  /** picks[seat] = a seat or 'skip'; extra[seat] = more fields (Cupid's pair, the frame, the silence); others: first option */
  const night = (picks: Record<number, number | 'skip'>, extra: Record<number, object> = {}) => {
    for (const [i, a] of s.alive.entries()) {
      if (!a || s.phase !== 'night' || s.night.done[i]) continue;
      const o = nightOptions(s, i);
      go({ t: 'night', seat: i, choice: picks[i] ?? (o.key === 'none' ? null : o.opts.find(x => !x.disabled)!.seat), ...(extra[i] ?? {}) });
    }
  };
  const day = (out: number | 'none') => { go({ t: 'startDay' }); go({ t: 'decide', choice: out }); if (s.phase === 'verdict' && !s.hunt) go({ t: 'nextNight' }); };
  go({ t: 'begin' });
  return { get s() { return s; }, get now() { return now; }, go, no, night, day, see: (i: number) => viewFor(s, i, now) as SeatView, table: () => viewFor(s, 'table', now) as PublicView };
}

// All, 13 (4 Mafia, no plain Citizen): 0 Godfather, 1 Framer, 2 Silencer, 3 Mafia, 4 Doctor, 5 Detective, 6 Bodyguard,
// 7 Hunter, 8 Mayor, 9 Cupid, 10 Watcher, 11 Jester, 12 Serial Killer
const ALL13: Role[] = [M, M, M, M, D, T, B, H, Y, U, W, J, K];
const SEATS = { sheikh: 0, framer: 1, silencer: 2 };
/** Night 1 with nobody dying but the Jester (the Serial Killer's pick): the Mafia hit the Mayor, the Doctor saves him. */
const QUIET = { 0: 8, 1: 8, 2: 8, 3: 8, 4: 8, 6: 4, 12: 11 };

test('B1: the All table by size, its Mafia range, the Framer and the Silencer; a 1.5 setup still deals the old All', () => {
  const c = (n: number, m: number) => modeCounts('all', n, { mafia: m, doctor: 1, detective: 1 }, false, OFF);
  assert.deepEqual(c(9, 3), { mafia: 3, doctor: 1, detective: 1, bodyguard: 1, hunter: 1, sniper: 0, jester: 1, mayor: 0, cupid: 0, watcher: 0, killer: 0 });
  assert.deepEqual(c(11, 3), { mafia: 3, doctor: 1, detective: 1, bodyguard: 1, hunter: 1, sniper: 0, jester: 1, mayor: 1, cupid: 1, watcher: 0, killer: 0 });
  assert.deepEqual(c(13, 4), { mafia: 4, doctor: 1, detective: 1, bodyguard: 1, hunter: 1, sniper: 0, jester: 1, mayor: 1, cupid: 1, watcher: 1, killer: 1 });
  assert.deepEqual(c(17, 5), { mafia: 5, doctor: 1, detective: 1, bodyguard: 1, hunter: 0, sniper: 1, jester: 1, mayor: 1, cupid: 1, watcher: 1, killer: 1 }, 'the Sniper from 17, never with the Hunter');
  const r = (n: number) => mafiaRange('all', n, OFF);
  assert.deepEqual([r(9), r(11), r(13), r(17)], [{ min: 2, max: 3, def: 3 }, { min: 3, max: 3, def: 3 }, { min: 3, max: 4, def: 4 }, { min: 4, max: 5, def: 5 }]);
  assert.deepEqual(mafiaRange('all', 9, { reveal: true }), { min: 3, max: 3, def: 3 }, 'the lean narrows it (reveal on helps the town: the lower count goes)');
  assert.deepEqual([hasFramer('all', 9, true), hasSilencer('all', 10, true), hasSilencer('all', 11, true), hasFramer('all', 9)], [true, false, true, false]);
  const names = (n: number) => Array.from({ length: n }, (_, i) => 'N' + i);
  for (let n = 9; n <= 20; n++) {
    const range = mafiaRange('all', n, OFF)!;
    for (let m = range.min; m <= range.max; m++) {
      const g = createGame({ names: names(n), counts: { mafia: m, doctor: 1, detective: 1 }, rules: { ...DEFAULT_RULES, ...OFF }, mode: 'all' }, seeded(n * 10 + m));
      assert.ok(g.ok, `${n} ${m}`);
      const s = g.state, k = (x: Role) => s.roles.filter(y => y === x).length;
      assert.equal(s.rv, 4); assert.equal(k(M), m);
      assert.ok(s.framer !== undefined && s.roles[s.framer] === M && s.framer !== s.sheikh, 'the Framer');
      assert.equal(s.silencer !== undefined, n >= 11, 'the Silencer from 11');
      assert.equal(k(K) + k(W), n >= 13 ? 2 : 0); assert.equal(k(U) + k(Y), n >= 11 ? 2 : 0); assert.ok(!(k('sniper') && k(H)));
      if (n === 13 && m === 4) assert.equal(k(C), 0, 'Q3: a full table');
    }
    const old = createGame({ names: names(n), counts: { mafia: 1, doctor: 1, detective: 1 }, rules: { ...DEFAULT_RULES, ...OFF }, mode: 'all', oldAll: true }, seeded(n));
    assert.ok(old.ok);
    assert.deepEqual([...new Set(old.state.roles)].sort(), [B, C, T, D, J, M, 'sniper'].sort(), 'E-B13: the old deck');
    assert.ok(old.state.rv !== 4 && old.state.framer === undefined && old.state.silencer === undefined);
  }
});

test('E-B9, E-B10, E-B11: the Framer frames the Serial Killer, the Silencer silences him, the Watcher sees him visit', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.night({ ...QUIET, 5: 12, 10: 11 }, { 1: { frame: 12 }, 2: { silence: 12 }, 9: { pair: 10 } });
  assert.deepEqual(g.s.alive.map((a, i) => (a ? -1 : i)).filter(i => i >= 0), [11], 'only the Jester died');
  const n = g.s.log.findLast(e => e.t === 'night')!;
  assert.ok(n.t === 'night');
  assert.deepEqual(n.read, [true], 'E-B9: the Detective reads him Mafia');
  assert.ok(n.watch?.some(([w, t, vs]) => w === 10 && t === 11 && vs.includes(12)), 'E-B11: the Watcher sees the Serial Killer');
  assert.equal(g.table().silenced, 12);
  g.go({ t: 'startDay' }); g.go({ t: 'startVote', open: false });
  assert.equal(g.s.vote!.votes[12], 'abstain', 'E-B10: he can\'t vote');
  g.no({ t: 'vote', seat: 12, choice: 0 }, 'done');
});

test('E-B1, E-B2: a Serial Killer lover shows "Serial Killer"; he and a town lover as the last two win as the Lovers', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.night(QUIET, { 9: { choice: 9, pair: 12 } });  // Cupid links himself and the Serial Killer
  assert.deepEqual(g.see(9).lover, { seat: 12, side: 'killer' });
  assert.deepEqual(g.see(12).lover, { seat: 9, side: 'town' });
  for (const i of [0, 1, 2, 3, 4, 5, 6, 7, 8, 10]) { assert.equal(g.s.winner, null, `before removing ${i}`); g.go({ t: 'remove', seat: i }); }
  assert.equal(g.s.winner, 'lovers', 'E-B2: not the Serial Killer');
});

test('E-B3: the Serial Killer and a Mafia lover as the last two: the Lovers win (as before)', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.night(QUIET, { 9: { choice: 3, pair: 12 } });
  assert.deepEqual(g.see(3).lover, { seat: 12, side: 'killer' });
  assert.deepEqual(g.see(12).lover, { seat: 3, side: 'mafia' });
  for (const i of [0, 1, 2, 4, 5, 6, 7, 8, 9, 10]) g.go({ t: 'remove', seat: i });
  assert.equal(g.s.winner, 'lovers');
});

test('E-B4: the Serial Killer kills his own lover: he dies of a broken heart', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.night({ ...QUIET, 12: 9 }, { 9: { choice: 9, pair: 12 } });
  assert.equal(g.s.alive[9], false); assert.equal(g.s.alive[12], false);
  assert.deepEqual(g.s.stats.hearts, [12]);
  assert.equal(g.s.winner, null);
});

test('E-B8: the Serial Killer\'s lover is voted out: he dies of a broken heart, and the game goes on', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.night(QUIET, { 9: { choice: 9, pair: 12 } });
  g.day(9);
  assert.equal(g.s.alive[12], false); assert.deepEqual(g.s.stats.hearts, [12]);
  assert.equal(g.s.winner, null); assert.equal(g.s.phase, 'night');
});

test('C1: the vote timer: its end is on every screen; when it runs out, who hasn\'t voted abstains (E-V3, ties)', () => {
  const g = deal(ALL13, 'all', SEATS, { reveal: false, voteT: 60 });
  g.night(QUIET, { 9: { choice: 9, pair: 10 } });
  g.go({ t: 'startDay' }); g.go({ t: 'startVote', open: false });
  const end = g.now + 60_000;
  assert.equal(g.s.vote!.endsAt, end);
  assert.deepEqual(g.table().timer, { end }); assert.deepEqual(g.see(4).timer, { end });
  g.go({ t: 'vote', seat: 0, choice: 5 }); g.go({ t: 'vote', seat: 4, choice: 0 });
  g.go({ t: 'skipPending' });  // the timer ran out (the room sends it)
  assert.equal(g.s.phase, 'verdict');
  assert.equal(g.s.verdict!.kind, 'tie', 'one vote each: the tie rule');
  assert.ok(Object.entries(g.s.vote!.votes).every(([i, v]) => +i === 0 || +i === 4 || v === 'abstain'));
  g.go({ t: 'nextNight' });
  g.night({ 0: 8, 1: 8, 2: 8, 3: 8, 4: 8, 6: 5, 12: 6 });
  g.go({ t: 'startDay' }); g.go({ t: 'startVote', open: false }); g.go({ t: 'skipPending' });
  assert.equal(g.s.verdict!.out, null, 'E-V3: nobody voted, nobody out');
  // no timer: the vote's shape is as before 1.6.0
  const o = deal(ALL13, 'all', SEATS);
  o.night(QUIET, { 9: { choice: 9, pair: 10 } }); o.go({ t: 'startDay' }); o.go({ t: 'startVote', open: false });
  assert.ok(!('endsAt' in o.s.vote!)); assert.equal(o.table().timer, null);
});

// Jester mode, 6 (1 Mafia): 0 Mafia, 1 Doctor, 2 Jester, 3-5 Citizens
const JS6: Role[] = [M, D, J, C, C, C];
/** The Doctor may not protect himself and not the same player twice: the lean stays 0 with Reveal roles on (1 Mafia allowed) */
const LEAN0 = { self: false, rep: true };

test('C2: "the Mafia can win tonight" with Reveal roles on; never with it off, a Doctor alive or after a removal (E-L1, E-L4)', () => {
  const play = (rules: Partial<Rules>) => {
    const g = deal(JS6, 'jester', {}, { ...LEAN0, ...rules });
    g.night({ 0: 1, 1: 3 });  // the Doctor dies
    assert.equal(g.table().mafiaTonight, undefined, '1 Mafia against 4');
    g.day(3); g.night({ 0: 4 });
    return g;
  };
  const on = play({ reveal: true });
  assert.equal(on.table().mafiaTonight, true, 'a Mafia, the Jester and a Citizen');
  on.go({ t: 'startDay' }); assert.equal(on.see(2).mafiaTonight, true, 'all day, on every phone');
  on.go({ t: 'decide', choice: 'none' }); assert.equal(on.table().mafiaTonight, undefined, 'only in the morning and the day');
  on.go({ t: 'nextNight' }); on.night({ 0: 5 });
  assert.equal(on.s.winner, 'mafia');
  assert.equal(play({ reveal: false }).table().mafiaTonight, undefined, 'Q13: the count isn\'t public');
  const doc = deal(JS6, 'jester', {}, { ...LEAN0, reveal: true });
  doc.night({ 0: 3, 1: 2 }); doc.day(4); doc.night({ 0: 5, 1: 0 });
  assert.deepEqual(doc.s.alive, [true, true, true, false, false, false]);
  assert.equal(doc.table().mafiaTonight, undefined, 'E-L1: the Doctor may save');
  const rm = deal(JS6, 'jester', {}, { ...LEAN0, reveal: true });
  rm.night({ 0: 1, 1: 3 }); rm.go({ t: 'startDay' }); rm.go({ t: 'remove', seat: 3 }); rm.go({ t: 'decide', choice: 4 }); rm.go({ t: 'nextNight' });
  rm.night({ 0: 'skip' });  // E-L4: a skip doesn't matter
  assert.deepEqual(rm.s.alive, [true, false, true, false, false, true]);
  assert.equal(rm.table().mafiaTonight, undefined, 'a removed player\'s role is secret');
});

test('E-B5: a Jester lover and a town lover as the last two, no Mafia: the town wins (as in Lovers since 1.4.0)', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.night(QUIET, { 9: { choice: 11, pair: 4 } });  // Cupid links the Jester and the Doctor; the Serial Killer kills the Jester
  assert.equal(g.s.alive[11], false, 'the Jester died of the Serial Killer');
  assert.equal(g.s.alive[4], false, 'and the Doctor of a broken heart');
  const h = deal(ALL13, 'all', SEATS);
  h.night({ ...QUIET, 12: 10 }, { 9: { choice: 11, pair: 4 } });  // this time the Serial Killer hits the Watcher
  for (const i of [0, 1, 2, 3, 5, 6, 7, 8, 9, 12]) h.go({ t: 'remove', seat: i });
  assert.deepEqual(h.s.alive.map((a, i) => (a ? i : -1)).filter(i => i >= 0), [4, 11]);
  assert.equal(h.s.winner, 'citizens', 'not the Lovers: the Jester counts as town');
});

test('E-B6: Cupid links a player the host removes before the night ends: the partner still learns him, no broken heart', () => {
  const g = deal(ALL13, 'all', SEATS);
  g.go({ t: 'night', seat: 9, choice: 5, pair: 6 });
  g.go({ t: 'remove', seat: 5 });
  g.night(QUIET);
  assert.equal(g.s.alive[6], true, 'no broken heart for a removal');
  assert.deepEqual(g.see(6).lover, { seat: 5, side: 'town' });
  for (const i of [0, 1, 2, 3, 4, 7, 8, 10, 12]) g.go({ t: 'remove', seat: i });
  assert.equal(g.s.winner, 'citizens', 'no couple win: it needs both alive');
});

// [Ben] E-B7 as the PRD wrote it ("nobody left to shoot") can't happen in All: the Serial Killer and one other as the last
// two already ends the game, and a night has only two kills. The nearest case: the Hunter, a Mafia and the Serial Killer.
test('E-B7: the Hunter, a Mafia and the Serial Killer; the Mafia kill the Serial Killer, he kills the Hunter: the last shot decides', () => {
  for (const shoot of [true, false]) {
    const g = deal(ALL13, 'all', SEATS);
    g.night(QUIET, { 9: { choice: 9, pair: 10 } });
    for (const i of [1, 2, 3, 4, 5, 6, 8, 9, 10]) g.go({ t: 'remove', seat: i });  // Cupid and his lover too: no broken heart
    g.day('none');
    g.night({ 0: 12, 12: 7 });
    assert.deepEqual(g.see(7).huntOpts, [0], 'only the Mafia left to shoot');
    g.go(shoot ? { t: 'hunt', seat: 7, choice: 0 } : { t: 'skipPending' });
    assert.equal(g.s.winner, shoot ? 'draw' : 'mafia', 'nobody left is a draw');
  }
});

test('[Quin Q14] a timed-out vote outside All (Classic, rv 2): the record any older phone can replay', () => {
  const g = deal([M, D, C, C, C], 'classic', {}, { reveal: false, voteT: 30 });
  g.night({ 0: 2, 1: 2 });
  g.go({ t: 'startDay' }); g.go({ t: 'startVote', open: false }); g.go({ t: 'vote', seat: 3, choice: 0 }); g.go({ t: 'skipPending' });
  assert.equal(g.s.rv, 2); assert.equal(g.s.verdict!.out, 0, 'one vote against nobody else\'s: out');
  assert.equal(g.s.winner, 'citizens');
});

test('C2: what stops the line (E-L2, E-L3, E-L5; [Quin Q3] any Sniper; a Hunter; [Quin Q13] a possible couple)', () => {
  const g = deal(JS6, 'jester', {}, { ...LEAN0, reveal: true });
  g.night({ 0: 1, 1: 3 }); g.day(3); g.night({ 0: 4 });
  const base = g.s, at = (f: (s: GameState) => void) => { const s: GameState = JSON.parse(JSON.stringify(base)); f(s); return mafiaCanWinTonight(s); };
  assert.equal(at(() => {}), true);
  assert.equal(at(s => { s.roles[2] = K; }), false, 'E-L2: the Serial Killer alive');
  assert.equal(at(s => { s.roles[2] = H; }), false, 'a Hunter alive');
  assert.equal(at(s => { s.roles[2] = 'sniper'; s.shotUsed = true; }), false, 'Q3: a Sniper, spent or not');
  assert.equal(at(s => { s.hunt = { seat: 1, from: 'night', endsAt: 0 }; }), false, 'E-L3: a Hunter taking aim');
  assert.equal(at(s => { s.lovers = [2, 5]; }), false, 'E-L5: a living couple');
  assert.equal(at(s => { s.roles[1] = U; }), false, 'Q13: Cupid in the deck, no broken heart yet');
  assert.equal(at(s => { s.roles[1] = U; s.stats.hearts = [3]; }), true, 'a couple that has died is public');
});

test('the scripted games replay in both engines (fixtures/records-s23.json; regenerate: UPDATE_FIXTURES=1)', () => {
  if (process.env.UPDATE_FIXTURES) writeFileSync(FILE, JSON.stringify(games) + '\n');
  const saved: GameRecord[] = JSON.parse(readFileSync(FILE, 'utf8'));
  assert.deepEqual(saved, games);
  saved.forEach((r, i) => { const x = replay(r); assert.ok(x.ok, `game ${i + 1}: ${!x.ok && x.error}`); });
  const all = games.find(r => r.mode === 'all')!;
  const bad = (r: GameRecord, e: string) => { const x = replay(r); assert.equal(x.ok ? 'ok' : x.error, e); };
  bad({ ...JSON.parse(JSON.stringify(all)), rv: 3 }, 'roles');                          // the new deck needs rv 4
  bad({ ...JSON.parse(JSON.stringify(games.find(r => r.mode === 'jester')!)), rv: 4 }, 'format');  // rv 4 is only All
});
