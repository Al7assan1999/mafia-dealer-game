// Sprint 22 (1.5.0): the fair board (his rulings T1-T5: the adjusted win rate, 5 games to be ranked, "Provisional"
// under 10, 5 games in a role for "Best X"), the running totals (D2: the board reads a row per player, not every game;
// a game counts once; the totals match a full count), and the quiet switch (T9).
import { env } from 'cloudflare:test';
import { describe, expect, it } from 'vitest';
import { board, boardGames, countGame, rank, refreshTitles } from '../src/stats.ts';
import { blank, loadTotals, type Tot } from '../src/totals.ts';
import { setup } from './helpers.ts';
import { DB } from './live.ts';
import fx from '../../packages/engine/fixtures/records-s22.json';

/** A player's totals: g games, w wins, and (role, games, wins) for the roles that matter here. */
const tot = (k: string, g: number, w: number, roles: [string, number, number][] = []): Tot => {
  const t = blank(k, null, k);
  t.g = g; t.w = w;
  for (const [r, rg, rw] of roles) (t.roles as any)[r] = [rg, rw];
  return t;
};

describe('the friends\' cases (his complaints, Sprint 22)', () => {
  // everyone's sums: a town that wins most games (60% of seats win), the Mafia 35% of the time
  const star = tot('*', 1000, 600, [['mafia', 200, 70], ['citizen', 800, 530]]);

  it('Mafia 3 of 3 is not "Best Mafia"; Mafia 15 of 25 is', () => {
    const p = new Map([['A', tot('A', 3, 3, [['mafia', 3, 3]])], ['B', tot('B', 25, 15, [['mafia', 25, 15]])]]);
    const { titles } = rank(p, star);
    expect(titles.mafia?.key).toBe('B');
    expect(titles.mafia?.ma).toBeCloseTo((15 + 10 * 0.35) / 35);  // 53%
  });

  it('4 of 5 is "Provisional", below 40 of 70; with 10 games it would be ranked on its own rate', () => {
    const p = new Map([['C', tot('C', 5, 4)], ['D', tot('D', 70, 40)]]);
    const { ranked } = rank(p, star);
    expect(ranked.map(x => [x.key, x.prov])).toEqual([['D', false], ['C', true]]);
    expect(ranked[1].r).toBeCloseTo((4 + 20 * 0.6) / 25);   // 64%
    expect(ranked[0].r).toBeCloseTo((40 + 20 * 0.6) / 90);  // 58%: below the 60% average, as his ruling T1 says it stays
    expect(rank(new Map([['C', tot('C', 10, 8)], ['D', tot('D', 70, 40)]]), star).ranked[0].key).toBe('C');
  });

  it('under 5 games: not ranked; a role with under 30 games uses its side\'s average, a side with under 30 the overall', () => {
    const { ranked, avg } = rank(new Map([['E', tot('E', 4, 4)]]), tot('*', 40, 20, [['mafia', 10, 2], ['citizen', 30, 18]]));
    expect(ranked[0].q).toBe(false);
    expect(avg.role('mafia')).toBe(0.5);       // 10 Mafia games: too few; the Mafia side is the same 10: the overall 50%
    expect(avg.role('citizen')).toBe(0.6);     // 30 Citizen games: enough
    expect(avg.role('doctor')).toBeCloseTo(18 / 30);  // none: the town's side
  });
});

let n = 0;
async function game(users: { id: string }[], winner: 'mafia' | 'citizens', o: { valid?: boolean; at?: number } = {}) {
  const id = 's22-' + ++n, db = DB();
  await db.batch([
    db.prepare("INSERT INTO games (id, host_id, winner, days, valid, rules, log, stats, played_at, source) VALUES (?, NULL, ?, 2, ?, '{}', '[]', ?, ?, 'online')")
      .bind(id, winner, o.valid === false ? 0 : 1, JSON.stringify({ first: 1, kills: [1], outs: [], saves: [], caught: [] }), o.at ?? 1_800_000_000_000),
    ...users.map((u, i) => db.prepare('INSERT INTO game_players (game_id, seat, user_id, name, role, alive) VALUES (?, ?, ?, ?, ?, 1)').bind(id, i, u.id, 'p' + i, i === 0 ? 'mafia' : 'citizen')),
  ]);
  return id;
}

describe('the running totals (D2)', () => {
  it('match a full count of the same games, after a game stops counting and after a rebuild (E-D5, E-D6)', async () => {
    const t = await setup(), us = [await t.user('Alpha'), await t.user('Bravo'), await t.user('Charlie'), await t.user('Delta')];
    const ids: string[] = [];
    for (let i = 0; i < 12; i++) { ids.push(await game(us, i % 3 ? 'citizens' : 'mafia')); await countGame(env as any, ids.at(-1)!, Date.now()); }
    // [Quin Q7] an independent count, written here: each seat's games, wins, Mafia games and wins, first kills
    const count = (games: Awaited<ReturnType<typeof boardGames>>) => {
      const m: Record<string, number[]> = {};
      for (const g of games) g.seats.forEach((st, i) => {
        const x = m[st.key] ??= [0, 0, 0, 0, 0], win = g.winner === (st.role === 'mafia' ? 'mafia' : 'citizens');
        x[0]++; if (win) x[1]++; if (st.role === 'mafia') { x[2]++; if (win) x[3]++; } if (g.ev.first === i) x[4]++;
      });
      return Object.entries(m).sort();
    };
    const same = async () => {
      const games = await boardGames(env as any, 'all', 0, Date.now());
      const { players, star } = await loadTotals(DB(), ['online', 'wifi', 'old'], 0, Date.now());
      const got = rank(players, star);
      expect(got.ranked.map(p => [p.key, [p.g, p.w, p.mg, p.mw, p.fk]]).sort()).toEqual(count(games));
      // the titles, and "Last 30 days", agree with the same games counted in memory
      const mem = board(games);
      expect(Object.fromEntries(Object.entries(got.titles).map(([k, v]) => [k, v?.key ?? null]))).toEqual(Object.fromEntries(Object.entries(mem.titles).map(([k, v]) => [k, v?.key ?? null])));
      const d30 = await loadTotals(DB(), ['online', 'wifi', 'old'], 30, Date.now());
      expect(rank(d30.players, d30.star).ranked.map(p => [p.key, p.g, p.w])).toEqual(board(games.filter(g => g.playedAt >= Date.now() - 30 * 86400e3)).ranked.map(p => [p.key, p.g, p.w]));
    };
    await same();
    await DB().prepare('UPDATE games SET valid = 0 WHERE id = ?').bind(ids[0]).run();
    await refreshTitles(env as any, { push: async () => [], now: () => Date.now() }, false, { game: ids[0] });
    await same();
    expect((await t.call('GET', '/v1/stats', { token: us[0].token })).json.games).toBe(11);
    await refreshTitles(env as any, { push: async () => [], now: () => Date.now() }, true, 'rebuild');
    await same();
  });

  it('a game counts once, however often it is reported (two rooms, a double tap)', async () => {
    const t = await setup(), us = [await t.user('Alpha'), await t.user('Bravo'), await t.user('Charlie'), await t.user('Delta')];
    const id = await game(us, 'mafia');
    const deps = { push: async () => [], now: () => Date.now() };
    await Promise.all([refreshTitles(env as any, deps, false, { game: id }), refreshTitles(env as any, deps, false, { game: id })]);
    await refreshTitles(env as any, deps, false, { game: id });
    expect((await t.call('GET', '/v1/stats', { token: us[0].token })).json.games).toBe(1);
    expect((await t.call('GET', '/v1/stats', { token: us[0].token })).json.me).toMatchObject({ g: 1, w: 1 });
  });

  it('the board reads the same number of rows with 1,000 games as with 10 (it reads players, not games)', async () => {
    const reads = async (games: number) => {
      const t = await setup(), us = [await t.user('Alpha'), await t.user('Bravo'), await t.user('Charlie'), await t.user('Delta')], db = DB();
      for (let i = 0; i < games; i += 50) {
        const batch = Array.from({ length: Math.min(50, games - i) }, (_, k) => 'r' + games + '-' + (i + k));
        await db.batch(batch.flatMap(id => [
          db.prepare("INSERT INTO games (id, host_id, winner, days, valid, rules, log, stats, played_at, source) VALUES (?, NULL, 'citizens', 2, 1, '{}', '[]', '{\"first\":null,\"kills\":[],\"outs\":[],\"saves\":[],\"caught\":[]}', 1800000000000, 'online')").bind(id),
          ...us.map((u, s) => db.prepare("INSERT INTO game_players (game_id, seat, user_id, name, role, alive) VALUES (?, ?, ?, 'p', 'citizen', 1)").bind(id, s, u.id)),
        ]));
      }
      await refreshTitles(env as any, { push: async () => [], now: () => Date.now() }, true, 'rebuild');
      const r = await loadTotals(db, ['online', 'wifi', 'old'], 0, Date.now());
      expect(r.star.n).toBe(games);
      return r.rowsRead;
    };
    const ten = await reads(10), many = await reads(1000);
    expect(many).toBe(ten);
    expect(ten).toBeGreaterThan(0);  // a real count (D1's rows_read), not a missing one
    expect(ten).toBeLessThan(20);
  }, 60_000);
});

describe('the switch (T9)', () => {
  it('the first 1.5.0 build moves the titles quietly: no "you lost a title" notes', async () => {
    const t = await setup(), us = [await t.user('Alpha'), await t.user('Bravo'), await t.user('Charlie'), await t.user('Delta')], db = DB();
    for (let i = 0; i < 6; i++) await game(us, 'citizens');
    // 1.4.x left its holders: someone the new rule doesn't pick
    await db.prepare("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES ('titles', ?, 0)").bind(JSON.stringify({ best: us[0].id, first: us[3].id })).run();
    expect((await t.call('GET', '/v1/stats', { token: us[0].token })).json.titles.best.handle).not.toBe('Alpha');
    expect(t.pushes).toEqual([]);
    expect((await db.prepare("SELECT count(*) AS n FROM bell_notes").first<{ n: number }>())!.n).toBe(0);
  });

  it('1.4.x phones read the adjusted rate where they show the win rate (R10), and every rate comes with its games', async () => {
    const t = await setup(), us = [await t.user('Alpha'), await t.user('Bravo'), await t.user('Charlie'), await t.user('Delta')];
    for (let i = 0; i < 5; i++) await game(us, 'mafia');
    const me = (await t.call('GET', '/v1/stats', { token: us[0].token })).json.me;
    expect(me).toMatchObject({ g: 5, w: 5, raw: 1, prov: true });
    expect(me.r).toBeLessThan(1);  // the adjusted rate, not 100%
  });
});

describe('rooms sleep between actions (D1)', () => {
  it('through a game the room only wakes for the night timer and the 12-hour close; a silent phone is found by the next message', async () => {
    const { account, api, connect, roomStub } = await import('./live.ts');
    const { runInDurableObject } = await import('cloudflare:test');
    const { DEFAULT_RULES } = await import('@mafia/engine');
    const { ROLES14_BUILD } = await import('@mafia/protocol');
    await setup();
    const accts = await Promise.all(['Sleepa', 'Sleepb', 'Sleepc', 'Sleepd'].map(h => account(h + Math.random().toString(36).slice(2, 6))));
    const { json } = await api('POST', '/v1/rooms', accts[0].token);
    const ps: any[] = [];
    for (const a of accts) { const p = await connect(`/v1/rooms/${json.code}/ws?v=${ROLES14_BUILD}`, a.token); await p.until(() => p.room, 'room'); ps.push(p); }
    const [host] = ps, alarm = () => runInDurableObject(roomStub(json.code), (_o, s) => s.storage.getAlarm());
    await host.until(() => host.room.members.length === 4, 'four');
    host.send({ t: 'setup', buzzMax: 3, rules: { ...DEFAULT_RULES, nightT: 30 }, counts: { mafia: 1, detective: 0 }, mode: 'classic' });
    await host.until(() => host.room.rules.nightT === 30, 'setup');
    host.send({ t: 'deal' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    expect(await alarm()).toBeGreaterThan(Date.now() + 3600e3);  // the deal: nothing on a clock
    host.send({ t: 'start' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'night', 'night')));
    const night = await alarm();
    expect(night).toBeGreaterThan(Date.now() + 20e3);              // the night timer (30 s), not a 30 s look at the sockets
    expect(night).toBeLessThanOrEqual(Date.now() + 31e3);
    for (const p of ps) p.send({ t: 'night', day: 1, choice: p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled).seat });
    await host.until(() => host.view.phase === 'morning' || host.view.phase === 'end', 'morning');
    expect(await alarm()).toBeGreaterThan(Date.now() + 3600e3);    // the morning and the day: asleep until someone acts
    // [Quin Q6] a phone goes silent mid-game: the next message anyone sends marks it away, with no wake-up to look
    await runInDurableObject(roomStub(json.code), (_o, s) => { for (const w of s.getWebSockets(accts[3].id)) w.serializeAttachment({ at: Date.now() - 31e3 }); });
    ps[1].send({ t: 'chat', text: 'hi' });
    await ps[0].until(() => ps[0].room.members.find((m: any) => m.uid === accts[3].id)?.online === false, 'the silent phone is away');
    expect(await alarm()).toBeGreaterThan(Date.now() + 3600e3);
  }, 30_000);
});

describe('History names each game\'s MVP (P3)', () => {
  it('the list carries the MVP, with the reason the app writes out', async () => {
    const t = await setup(), us = [await t.user('Histoa'), await t.user('Histob'), await t.user('Histoc'), await t.user('Histod')], db = DB();
    await db.batch([
      db.prepare("INSERT INTO games (id, host_id, winner, days, valid, rules, log, stats, played_at, source) VALUES ('h1', NULL, 'citizens', 2, 1, '{}', '[]', ?, 1800000000000, 'online')")
        .bind(JSON.stringify({ first: 3, kills: [3], outs: [0], saves: [], caught: [[1, 0]], votes: [[2, 0], [1, 0]], order: [3, 0] })),
      ...us.map((u, i) => db.prepare('INSERT INTO game_players (game_id, seat, user_id, name, role, alive) VALUES (?, ?, ?, ?, ?, ?)')
        .bind('h1', i, u.id, ['Ma', 'Det', 'Cit', 'Cat'][i], ['mafia', 'detective', 'citizen', 'citizen'][i], i === 0 || i === 3 ? 0 : 1)),
    ]);
    const g = (await t.call('GET', '/v1/games', { token: us[2].token })).json.games[0];
    // the Detective: a catch (+3), a right vote (+2), alive (+1)
    // [S24] his §9: P3's right vote (+4) and being alive (+3); a catch kept only in the old stats is no check
    // [2026-12-09] every town role gets the vote and alive points: the Detective has the same 7, and the lower seat
    const parts = [{ k: 'votes', n: 1, pts: 4 }, { k: 'alive', n: 1, pts: 3 }];
    expect(g.mvp).toEqual({ seat: 1, name: 'Det', why: 'points', n: 7, parts, parts2: parts });
    expect(g.names).toEqual(['Ma', 'Det', 'Cit', 'Cat']);
  });

  it('[Quin Q3] a game from before 1.5.0 (no votes kept): no MVP line in the list, and its page gets the record to replay', async () => {
    const t = await setup(), us = [await t.user('Olda'), await t.user('Oldb'), await t.user('Oldc'), await t.user('Oldd')], db = DB();
    await db.batch([
      db.prepare("INSERT INTO games (id, host_id, winner, days, valid, rules, log, stats, played_at, source, record) VALUES ('h2', NULL, 'citizens', 2, 1, '{}', '[]', ?, 1800000000000, 'online', ?)")
        .bind(JSON.stringify({ first: 3, kills: [3], outs: [0], saves: [], caught: [] }), JSON.stringify({ format: 1, deal: 1 })),
      ...us.map((u, i) => db.prepare('INSERT INTO game_players (game_id, seat, user_id, name, role, alive) VALUES (?, ?, ?, ?, ?, 1)').bind('h2', i, u.id, 'p' + i, i ? 'citizen' : 'mafia')),
    ]);
    expect((await t.call('GET', '/v1/games', { token: us[1].token })).json.games[0].mvp).toBeUndefined();
    expect((await t.call('GET', '/v1/games/h2', { token: us[1].token })).json.record).toEqual({ format: 1, deal: 1 });
  });

  it('[2026-12-09] a game from before 1.5.0 with a record that replays: the list names its MVP from the record', async () => {
    const t = await setup(), u = await t.user('Olde'), db = DB(), { rec, mvp: want } = fx[0] as { rec: { names: string[] }; mvp: { seat: number } };
    await db.batch([
      db.prepare("INSERT INTO games (id, host_id, winner, days, valid, rules, log, stats, played_at, source, record) VALUES ('h3', NULL, 'citizens', 2, 0, '{}', '[]', ?, 1800000000000, 'online', ?)")
        .bind(JSON.stringify({ first: null, kills: [], outs: [], saves: [], caught: [] }), JSON.stringify(rec)),
      ...rec.names.map((n, i) => db.prepare('INSERT INTO game_players (game_id, seat, user_id, name, role, alive) VALUES (?, ?, ?, ?, ?, 1)').bind('h3', i, i ? null : u.id, n, 'citizen')),
    ]);
    expect((await t.call('GET', '/v1/games', { token: u.token })).json.games[0].mvp).toMatchObject({ ...want, name: rec.names[want.seat] });
  });
});

describe('[Quin Q1] a phone left connected for 12 hours with no messages', () => {
  it('the room looks again in 12 hours: its next wake-up is never in the past', async () => {
    const { account, api, connect, roomStub } = await import('./live.ts');
    const { runDurableObjectAlarm, runInDurableObject } = await import('cloudflare:test');
    const { ROLES14_BUILD } = await import('@mafia/protocol');
    await setup();
    const a = await account('Idlea' + Math.random().toString(36).slice(2, 6));
    const { json } = await api('POST', '/v1/rooms', a.token);
    const p = await connect(`/v1/rooms/${json.code}/ws?v=${ROLES14_BUILD}`, a.token);
    await p.until(() => p.room, 'room');
    const stub = roomStub(json.code);
    // 13 hours of nothing but the phone's own pings (Cloudflare answers those: they never touch lastActive)
    await runInDurableObject(stub, async (_o, s) => {
      const st = await s.storage.get<any>('room'); st.lastActive = Date.now() - 13 * 3600e3; await s.storage.put('room', st);
      for (const w of s.getWebSockets()) w.serializeAttachment({ at: Date.now() });
      await s.storage.setAlarm(Date.now());
    });
    expect(await runDurableObjectAlarm(stub)).toBe(true);
    const next = await runInDurableObject(stub, (_o, s) => s.storage.getAlarm());
    expect(next).toBeGreaterThan(Date.now() + 11 * 3600e3);
    expect(p.closed).toBe(false);
  });
});
