// Sprint 24 (1.7.0): the points rating on the server (docs/sprint-24-prd.md, his §7, §8, §10, §11, §12.5): an online
// game is rated once as it ends, with its audit rows; leaving costs −20; the boards from 10 rated games, Friends and
// Global, per mode, per season; the best role from 5 games, the best player of a role from 10; the recalculation.
import { beforeEach, describe, expect, it } from 'vitest';
import { createGame, DEFAULT_RULES, nightOptions, RATING, seasonOf, startRecord, step, type GameState, type Role } from '@mafia/engine';
import { ROLES16_BUILD } from '@mafia/protocol';
import { changesFor, rateAll, rateGame, syncRating, type RatedGame } from '../src/ratings.ts';
import { setup } from './helpers.ts';
import { account, api, connect, DB, type Sock } from './live.ts';

beforeEach(async () => { await setup(); });

/** A finished game with exactly these roles and this result (the engine's own state, as a room ends it). */
function ended(roles: Role[], winner: GameState['winner'], alive: boolean[] = roles.map(() => true)): GameState {
  const c = createGame({ names: roles.map((_, i) => 'P' + i), counts: { mafia: roles.filter(r => r === 'mafia').length, doctor: 1, detective: 0 }, rules: DEFAULT_RULES, mode: 'classic' }, () => 0);
  if (!c.ok) throw new Error(c.error);
  return { ...c.state, roles, sheikh: roles.indexOf('mafia'), winner, alive, phase: 'end' };
}
const game = (s: GameState, uids: (string | null)[], playedAt = Date.UTC(2026, 11, 2), left: number[] = [], id = 'g' + Math.random()): RatedGame =>
  ({ id, playedAt, s, uids, left: new Set(left) });

describe('rating a game (his §5–§7)', () => {
  it('every seat\'s change with its audit row; placement ×1.5; the MVP +5; once only', async () => {
    const us = await Promise.all(['Ra', 'Rb', 'Rc', 'Rd', 'Re'].map(h => account(h + Math.random().toString(36).slice(2, 6))));
    const s = ended(['mafia', 'doctor', 'citizen', 'citizen', 'citizen'], 'citizens', [false, true, true, true, true]);
    s.stats.votes = [[2, 0]];  // P3 voted the Mafia out: his performance makes him the MVP
    const g = game(s, us.map(u => u.id)), db = DB();
    const rows = await rateGame(db, g, 1);
    expect(rows.map(r => [r.role, r.result, r.change])).toEqual([
      ['godfather', 'loss', -18], ['doctor', 'win', 21], ['citizen', 'win', 17 + 5], ['citizen', 'win', 17], ['citizen', 'win', 17]]);  // ×1.5 placement
    const audit = await db.prepare('SELECT * FROM rating_changes WHERE uid = ?').bind(us[2].id).first<any>();
    expect(audit).toMatchObject({ role: 'citizen', result: 'win', base: 11, size: 1, place: 1.5, mvp: 5, change: 22, perf: 7, season: '2026-12', mode: 'classic' });
    const r = await db.prepare(`SELECT mode, season, rating, games, wins FROM ratings WHERE uid = ? ORDER BY mode, season`).bind(us[2].id).all();
    expect(r.results).toEqual([
      { mode: '*', season: '2026-12', rating: 1022, games: 1, wins: 1 }, { mode: '*', season: 'all', rating: 1022, games: 1, wins: 1 },
      { mode: 'classic', season: '2026-12', rating: 1022, games: 1, wins: 1 }, { mode: 'classic', season: 'all', rating: 1022, games: 1, wins: 1 }]);
    expect(await rateGame(db, g, 2)).toEqual([]);  // the same game again: nothing
    expect((await db.prepare('SELECT COUNT(*) n FROM rating_changes').first<{ n: number }>())!.n).toBe(5);
  });

  it('placement ends after 10 rated games; under 4 players and unfinished games are not rated; a draw is 0; a removal −20', () => {
    const s = ended(['mafia', 'citizen', 'citizen', 'doctor'], 'mafia');
    expect(changesFor(game(s, ['a', 'b', 'c', 'd']), u => (u === 'a' ? 10 : 9)).map(r => r.place)).toEqual([1, 1.5, 1.5, 1.5]);
    expect(changesFor(game({ ...s, winner: null }, ['a', 'b', 'c', 'd']), () => 0)).toEqual([]);
    const three = { ...s, names: s.names.slice(0, 3), roles: s.roles.slice(0, 3), alive: s.alive.slice(0, 3) };
    expect(changesFor(game(three, ['a', 'b', 'c']), () => 0)).toEqual([]);
    expect(changesFor(game({ ...s, winner: 'draw' }, ['a', 'b', 'c', 'd']), () => 20).map(r => r.change)).toEqual([0, 0, 0, 0]);
    const rm = { ...s, stats: { ...s.stats, removed: [2] } };
    expect(changesFor(game(rm, ['a', 'b', 'c', 'd'], undefined, [1]), () => 20).map(r => [r.result, r.change])).toEqual([
      ['win', 21 + 5], ['left', -20], ['left', -20], ['loss', -15]]);  // the only winner is the MVP
  });

  it('§11: the recalculation replays in order; a season starts at 1,000, all time carries on (§8.3)', () => {
    const s = ended(['mafia', 'citizen', 'citizen', 'doctor'], 'citizens', [false, true, true, true]);
    const { ratings } = rateAll([game(s, ['a', 'b', 'c', 'd'], Date.UTC(2026, 11, 31, 20)), game(s, ['a', 'b', 'c', 'd'], Date.UTC(2027, 0, 1, 1))]);
    const b = (season: string) => ratings.find(r => r.uid === 'b' && r.mode === '*' && r.season === season)!.rating;
    expect([b('2026-12'), b('2027-01'), b('all')]).toEqual([1022, 1022, 1022]);  // 11 x 1.5 placement + the MVP's 5, twice; all time is the best season, not 1044
    expect(seasonOf(Date.UTC(2027, 0, 1, 1))).toBe('2027-01');
  });

  it('all time = the best season-end rating, never a sum: a bad season does not lower it, a better one raises it (live and recalculated)', async () => {
    const us = await Promise.all(['Sa', 'Sb', 'Sc', 'Sd'].map(h => account(h + Math.random().toString(36).slice(2, 6))));
    const win = ended(['mafia', 'citizen', 'citizen', 'doctor'], 'citizens', [false, true, true, true]), lose = ended(['mafia', 'citizen', 'citizen', 'doctor'], 'mafia', [true, true, true, true]);
    const ids = us.map(u => u.id), db = DB();
    const plan = [[win, Date.UTC(2026, 11, 5)], [lose, Date.UTC(2027, 0, 5)], [win, Date.UTC(2027, 1, 5)]] as const;
    const read = async (uid: string) => Object.fromEntries((await db.prepare(`SELECT season, rating, games FROM ratings WHERE uid = ? AND mode = '*'`).bind(uid).all<any>()).results.map((r: any) => [r.season, [r.rating, r.games]]));
    const live: Record<string, number[]>[] = [];
    for (const [i, [s, at]] of plan.entries()) { await rateGame(db, game(s, ids, at, [], `g${i}`), 1); live.push(await read(ids[1])); }
    const pure = rateAll(plan.map(([s, at], i) => game(s, ids, at, [], `g${i}`))).ratings.filter(r => r.uid === ids[1] && r.mode === '*');
    // b (a winner): Dec up, Jan down, Feb up again; all time follows the highest season rating only
    expect(live[0]['all'][0]).toBe(live[0]['2026-12'][0]);
    expect(live[1]['all'][0]).toBe(live[1]['2026-12'][0]);  // January's loss does not pull it down
    expect(live[1]['2027-01'][0]).toBeLessThan(1000);
    expect(live[2]['all']).toEqual([Math.max(live[2]['2026-12'][0], live[2]['2027-01'][0], live[2]['2027-02'][0]), 3]);  // games stay a total
    expect(pure.find(r => r.season === 'all')!.rating).toBe(live[2]['all'][0]);  // the recalculation agrees with the live rating
  });
});

describe('an online game, played through the room', () => {
  async function table(n: number) {
    const accts = await Promise.all(Array.from({ length: n }, (_, i) => account('O' + i + 'x' + Math.random().toString(36).slice(2, 6))));
    const { json } = await api('POST', '/v1/rooms', accts[0].token);
    const ps: Sock[] = [];
    for (const a of accts) { const p = await connect(`/v1/rooms/${json.code}/ws?v=${ROLES16_BUILD}`, a.token); await p.until(() => p.room, 'room'); ps.push(p); }
    await ps[0].until(() => ps[0].room.members.length === n, 'all in');
    return { ps, accts, code: json.code as string };
  }
  it('[Quin Q3] a phone gone 20 s before its player is killed: no −20; one gone 3 minutes before: −20', async () => {
    const { runInDurableObject } = await import('cloudflare:test');
    const { roomStub } = await import('./live.ts');
    for (const [awayMs, want] of [[20_000, 'loss'], [180_000, 'left']] as const) {
      const { ps, accts, code } = await table(5), [host] = ps;
      host.send({ t: 'setup', buzzMax: 3, rules: { ...DEFAULT_RULES, reveal: false, skip: false, voteT: 0 }, counts: { mafia: 1, detective: 0 }, mode: 'classic' });
      await host.until(() => host.room.counts, 'setup');
      host.send({ t: 'deal' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
      host.send({ t: 'start' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'night', 'night')));
      const maf = ps.find(p => p.view.role === 'mafia')!, doc = ps.find(p => p.view.role === 'doctor')!;
      const victim = ps.find(p => p !== host && p !== maf && p !== doc)!, uid = accts[ps.indexOf(victim)].id;
      // his phone went quiet awayMs ago (as a close or the sweep would record it)
      await runInDurableObject(roomStub(code), async (_o, s) => { const st = await s.storage.get<any>('room'); st.away = { [uid]: Date.now() - awayMs }; await s.storage.put('room', st); });
      for (const p of ps) p.send({ t: 'night', day: 1, choice: p === maf ? victim.view.seat : p === doc ? doc.view.night.opts.find((o: any) => !o.disabled && o.seat !== victim.view.seat && o.seat !== maf.view.seat).seat
        : p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled).seat });
      await host.until(() => host.view.phase === 'morning', 'morning: he is dead');
      host.send({ t: 'startDay' }); await host.until(() => host.view.phase === 'day', 'day');
      host.send({ t: 'startVote', open: false }); await host.until(() => host.view.phase === 'vote', 'vote');
      for (const p of ps) if (p !== victim) p.send({ t: 'vote', choice: p === maf ? 'none' : maf.view.seat, id: p.view.voteId });
      await host.until(() => host.view.phase === 'end' && host.room.gameId, 'the town wins, saved');
      const row = await DB().prepare('SELECT result FROM rating_changes WHERE uid = ?').bind(uid).first<{ result: string }>();
      expect(row?.result, `away ${awayMs} ms`).toBe(want === 'loss' ? 'win' : 'left');  // his town won; away long enough: he left
    }
  }, 60_000);
  it('is rated when it ends; a player who left the room mid-game gets −20 (§7.2)', async () => {
    const { ps, accts } = await table(5), [host] = ps;
    host.send({ t: 'setup', buzzMax: 3, rules: { ...DEFAULT_RULES, reveal: false, skip: false, voteT: 0 }, counts: { mafia: 1, detective: 0 }, mode: 'classic' });
    await host.until(() => host.room.counts, 'setup');
    host.send({ t: 'deal' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    host.send({ t: 'start' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'night', 'night')));
    const maf = ps.find(p => p.view.role === 'mafia')!, leaver = ps.find(p => p !== host && p !== maf && p.view.role === 'citizen')!;
    leaver.send({ t: 'leave' });  // alive, mid-game
    await host.until(() => host.room.members.length === 4, 'left');
    const doc = ps.find(p => p.view.role === 'doctor')!, target = doc.view.night.opts.find((o: any) => !o.disabled && o.seat !== maf.view.seat).seat;
    for (const p of ps) if (p !== leaver && p.view.ph === 'night') p.send({ t: 'night', day: 1, choice: p.view.role === 'mafia' || p.view.role === 'doctor' ? target : p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled).seat });
    host.send({ t: 'continue' });  // the leaver's turn
    await host.until(() => host.view.phase === 'morning', 'morning');
    host.send({ t: 'startDay' }); await host.until(() => host.view.phase === 'day', 'day');
    host.send({ t: 'startVote', open: false }); await host.until(() => host.view.phase === 'vote', 'vote');
    for (const p of ps) if (p !== leaver && p !== maf) p.send({ t: 'vote', choice: maf.view.seat, id: p.view.voteId });
    maf.send({ t: 'vote', choice: 'none', id: maf.view.voteId });
    host.send({ t: 'continue' });
    await host.until(() => host.view.phase === 'end' && host.room.gameId, 'the end, saved');
    await host.until(async () => true, 'saved');
    const rows = (await DB().prepare('SELECT uid, result, change FROM rating_changes').all<{ uid: string; result: string; change: number }>()).results;
    expect(rows).toHaveLength(5);
    expect(rows.find(r => r.uid === accts[ps.indexOf(leaver)].id)).toMatchObject({ result: 'left', change: -20 });
    expect(rows.find(r => r.uid === accts[ps.indexOf(maf)].id)?.result).toBe('loss');
  }, 30_000);
});

describe('the boards (§8.1) and the per-role lists (§10)', () => {
  async function seed(rows: [string, number, number][], role: [string, string, number, number, number][] = []) {
    const db = DB(), s = seasonOf(1_800_000_000_000);  // the test clock
    for (const [uid, rating, games] of rows) for (const [mode, season] of [['*', 'all'], ['*', s], ['classic', 'all']])
      await db.prepare('INSERT INTO ratings (uid, mode, season, rating, games, wins) VALUES (?, ?, ?, ?, ?, ?)').bind(uid, mode, season, rating, games, Math.floor(games / 2)).run();
    for (const [uid, r, g, w, p] of role) await db.prepare('INSERT INTO role_stats (uid, role, games, wins, perf) VALUES (?, ?, ?, ?, ?)').bind(uid, r, g, w, p).run();
  }
  it('10 rated games to appear; ordered by rating with the win rate beside it; Friends; a mode; the season', async () => {
    const t = await setup(), a = await t.user('Boarda'), b = await t.user('Boardb'), c = await t.user('Boardc');
    await seed([[a.id, 1100, 10], [b.id, 1300, 9], [c.id, 1250, 12]]);
    const g = (await t.call('GET', '/v1/ranks?mode=*&scope=global&season=all', { token: a.token })).json;
    expect(g.rows.map((r: any) => [r.name.toLowerCase(), r.rating, r.tier])).toEqual([['boardc', 1250, 'gold'], ['boarda', 1100, 'silver']]);  // b: 9 games
    expect(g.rows[1]).toMatchObject({ games: 10, wins: 5, me: true });
    expect((await t.call('GET', '/v1/ranks?scope=global&season=all', { token: b.token })).json.me).toMatchObject({ rating: 1300, toGo: 1 });
    expect((await t.call('GET', '/v1/ranks?scope=friends&season=all', { token: a.token })).json.rows.map((r: any) => r.name.toLowerCase())).toEqual(['boarda']);
    expect((await t.call('GET', '/v1/ranks?mode=classic&season=all', { token: a.token })).json.rows).toHaveLength(2);
    expect((await t.call('GET', '/v1/ranks?mode=jester&season=all', { token: a.token })).json.rows).toHaveLength(0);
    expect((await t.call('GET', '/v1/ranks', { token: a.token })).json.season).toBe(seasonOf(1_800_000_000_000));
  });
  it('the best role from 5 games (else none); the best player of a role from 10 games, ties by win rate', async () => {
    const t = await setup(), a = await t.user('Rolea'), b = await t.user('Roleb');
    await seed([], [[a.id, 'mafia', 4, 3, 80], [a.id, 'doctor', 5, 2, 20], [b.id, 'mafia', 10, 6, 60], [a.id, 'citizen', 10, 5, 50], [b.id, 'citizen', 10, 6, 50]]);
    expect((await t.call('GET', `/v1/ranks/player/${a.id}`, { token: a.token })).json.bestRole).toBe('citizen');  // mafia: 4 games only
    expect((await t.call('GET', `/v1/ranks/player/${b.id}`, { token: a.token })).json).toMatchObject({ bestRole: 'mafia', all: { rating: RATING.start, tier: 'silver' } });
    const none = await t.user('Rolec');
    expect((await t.call('GET', `/v1/ranks/player/${none.id}`, { token: a.token })).json.bestRole).toBeNull();
    const roles = (await t.call('GET', '/v1/ranks/roles', { token: a.token })).json.roles;
    expect(roles.mafia.map((x: any) => x.name.toLowerCase())).toEqual(['roleb']);
    expect(roles.citizen.map((x: any) => x.name.toLowerCase())).toEqual(['roleb', 'rolea']);  // equal average: the higher win rate first
    expect(roles.doctor).toBeUndefined();
  });
});

describe('Quin\'s findings, fixed (David)', () => {
  it('[Q1] an account that hides from the board, or a banned one, is on no board, no best-of list, and its profile rating is its own', async () => {
    const t = await setup(), a = await t.user('Hidea'), b = await t.user('Hideb'), db = DB();
    for (const u of [a, b]) {
      await db.prepare(`INSERT INTO ratings (uid, mode, season, rating, games, wins) VALUES (?, '*', 'all', 1200, 12, 6)`).bind(u.id).run();
      await db.prepare(`INSERT INTO role_stats (uid, role, games, wins, perf) VALUES (?, 'mafia', 12, 6, 60)`).bind(u.id).run();
    }
    await db.prepare('UPDATE users SET on_board = 0 WHERE id = ?').bind(b.id).run();
    expect((await t.call('GET', '/v1/ranks?season=all', { token: a.token })).json.rows.map((r: any) => r.uid)).toEqual([a.id]);
    expect((await t.call('GET', '/v1/ranks/roles', { token: a.token })).json.roles.mafia.map((r: any) => r.uid)).toEqual([a.id]);
    expect((await t.call('GET', `/v1/ranks/player/${b.id}`, { token: a.token })).status).toBe(404);
    expect((await t.call('GET', `/v1/ranks/player/${b.id}`, { token: b.token })).json.all.rating).toBe(1200);  // his own
    await db.prepare('UPDATE users SET banned_at = 1 WHERE id = ?').bind(a.id).run();
    expect((await t.call('GET', '/v1/ranks?season=all', { token: b.token })).json.rows).toEqual([]);
  });

  it('[Q2] a game marked "doesn\'t count" takes its points back, once; counted again, they come back', async () => {
    const us = await Promise.all(['Va', 'Vb', 'Vc', 'Vd'].map(h => account(h + Math.random().toString(36).slice(2, 6))));
    const c = createGame({ names: ['A', 'B', 'C', 'D'], counts: { mafia: 1, doctor: 1, detective: 0 }, rules: DEFAULT_RULES, mode: 'classic' }, () => 0);
    if (!c.ok) throw new Error(c.error);
    let s = c.state;
    const rec = startRecord(s), go = (a: any) => { const r = step(rec, s, a, { rng: () => 0, now: 1 }); if (!r.ok) throw new Error(r.error); s = r.state; };
    go({ t: 'begin' });
    for (const i of [0, 1, 2, 3]) { const o = nightOptions(s, i); go({ t: 'night', seat: i, choice: o.key === 'none' ? null : o.opts.find((x: any) => !x.disabled)!.seat }); }
    go({ t: 'startDay' }); go({ t: 'decide', choice: s.roles.indexOf('mafia') });
    expect(s.winner).toBe('citizens');
    const db = DB(), id = 'mark1';
    await db.batch([
      db.prepare("INSERT INTO games (id, host_id, winner, days, valid, rules, log, stats, played_at, source, record) VALUES (?, NULL, 'citizens', 1, 1, '{}', '[]', '{}', ?, 'online', ?)")
        .bind(id, Date.UTC(2026, 11, 2), JSON.stringify(rec)),
      ...us.map((u, i) => db.prepare('INSERT INTO game_players (game_id, seat, user_id, name, role, alive) VALUES (?, ?, ?, ?, ?, ?)').bind(id, i, u.id, 'P' + i, s.roles[i], s.alive[i] ? 1 : 0)),
    ]);
    const all = async () => (await db.prepare(`SELECT uid, rating, games FROM ratings WHERE mode = '*' AND season = 'all' ORDER BY uid`).all<any>()).results;
    await syncRating(db, id, 1);  // valid, never rated: rated
    const rated = await all();
    expect(rated.every((r: any) => r.games === 1)).toBe(true);
    await db.prepare('UPDATE games SET valid = 0 WHERE id = ?').bind(id).run();
    await Promise.all([syncRating(db, id, 2), syncRating(db, id, 3)]);  // [Quin R1] two at the same moment: taken back once
    await syncRating(db, id, 5);  // and again later: nothing
    expect((await all()).map((r: any) => [r.rating, r.games])).toEqual(rated.map(() => [RATING.start, 0]));
    expect((await db.prepare('SELECT COUNT(*) n FROM rating_changes').first<any>()).n).toBe(0);
    await db.prepare('UPDATE games SET valid = 1 WHERE id = ?').bind(id).run();
    await syncRating(db, id, 4);
    expect(await all()).toEqual(rated);
  });

  it('[Q5] a player who left is never the MVP: the +5 goes to the next best of the winners', () => {
    const s = ended(['mafia', 'citizen', 'citizen', 'doctor'], 'citizens', [false, true, true, true]);
    s.stats.votes = [[1, 0], [2, 0]];  // P2 and P3 voted the Mafia out: 7 points each; P2 first by seat
    const rows = changesFor(game(s, ['a', 'b', 'c', 'd'], undefined, [1]), () => 20);
    expect(rows.map(r => [r.uid, r.result, r.mvp])).toEqual([['a', 'loss', 0], ['b', 'left', 0], ['c', 'win', 5], ['d', 'win', 0]]);
  });
});

describe('his Q22: the bell titles follow the points rating', () => {
  it('"Best player" is the top of the board, "Best Mafia" the best of the Mafia roles; the first switch is quiet, a later change rings', async () => {
    const { env } = await import('cloudflare:test');
    const { refreshTitles } = await import('../src/stats.ts');
    const t = await setup(), a = await t.user('Titlea'), b = await t.user('Titleb'), db = DB();
    const deps = { push: async () => [], now: () => 1_800_000_000_000 };
    const rate = (u: string, r: number) => db.prepare(`INSERT INTO ratings (uid, mode, season, rating, games, wins) VALUES (?, '*', 'all', ?, 12, 6)
      ON CONFLICT (uid, mode, season) DO UPDATE SET rating = excluded.rating`).bind(u, r).run();
    await rate(a.id, 1300); await rate(b.id, 1100);
    await db.prepare(`INSERT INTO role_stats (uid, role, games, wins, perf) VALUES (?, 'godfather', 6, 3, 60), (?, 'mafia', 6, 3, 30), (?, 'mafia', 12, 6, 60)`).bind(b.id, b.id, a.id).run();
    await refreshTitles(env as any, deps, false);
    const titles = async () => JSON.parse((await db.prepare("SELECT value FROM settings WHERE key = 'titles'").first<{ value: string }>())!.value);
    expect(await titles()).toMatchObject({ best: a.id, mafia: b.id, det: null, doc: null });  // b: 90 points in 12 Mafia games, a: 60
    expect((await db.prepare('SELECT COUNT(*) n FROM bell_notes').first<{ n: number }>())!.n).toBe(0);  // the switch, quietly
    await rate(b.id, 1400);
    await refreshTitles(env as any, deps, false);
    expect((await titles()).best).toBe(b.id);
    expect((await db.prepare("SELECT user_id FROM bell_notes WHERE kind = 'title_lost'").first<{ user_id: string }>())?.user_id).toBe(a.id);
  });
});
