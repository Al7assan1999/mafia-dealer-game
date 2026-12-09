// Sprint 27: the online lag fix. Players are told first and the database is written after; presence goes on its own
// line and never holds a move; a D1 error costs presence, never the game; the hub hands back its socket at once.
import { beforeEach, describe, expect, it } from 'vitest';
import { DEFAULT_RULES } from '@mafia/engine';
import { ROLES16_BUILD } from '@mafia/protocol';
import { timing } from '../src/room.ts';
import { setRoom } from '../src/hub.ts';
import { setup } from './helpers.ts';
import { account, api, befriend, connect, DB, sleep, type Sock } from './live.ts';

beforeEach(async () => { await setup(); });

const RULES = { ...DEFAULT_RULES, reveal: false, skip: false, voteT: 0 };
const PRESENCE_FAILS = `CREATE TRIGGER IF NOT EXISTS s27_presence BEFORE UPDATE OF room_code, room_status, room_size ON users
  BEGIN SELECT RAISE(ABORT, 's27: presence write fails'); END`;
const GAMES_FAIL = `CREATE TRIGGER IF NOT EXISTS s27_games BEFORE INSERT ON games BEGIN SELECT RAISE(ABORT, 's27: save fails'); END`;
/** Runs `f` with a D1 trigger in place (the plugin keeps D1 between tests of a file: always dropped after). */
async function withTrigger<T>(sql: string, f: () => Promise<T>) {
  await DB().prepare(sql).run();
  try { return await f(); } finally { await DB().prepare('DROP TRIGGER IF EXISTS ' + /EXISTS (\w+)/.exec(sql)![1]).run(); }
}

const room = (code: string, tok: string) => connect(`/v1/rooms/${code}/ws?v=${ROLES16_BUILD}`, tok);
async function table(n: number) {
  const accts = await Promise.all(Array.from({ length: n }, (_, i) => account('S' + i + 'x' + Math.random().toString(36).slice(2, 6))));
  const { json } = await api('POST', '/v1/rooms', accts[0].token);
  const ps: Sock[] = [];
  for (const a of accts) { const p = await room(json.code, a.token); await p.until(() => p.room, 'room'); ps.push(p); }
  await ps[0].until(() => ps[0].room.members.length === n, 'all in');
  return { ps, accts, code: json.code as string };
}
async function deal(ps: Sock[]) {
  const [host] = ps;
  host.send({ t: 'setup', buzzMax: 3, rules: RULES, counts: { mafia: 1, detective: 0 }, mode: 'classic' });
  await host.until(() => host.room.counts, 'setup');
  host.send({ t: 'deal' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
  host.send({ t: 'start' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'night', 'night')));
}
/** A night (the Mafia kills), a day, and the town votes the Mafia out. Every step is waited for on **every** phone,
 *  so a room that stops telling them fails here. */
async function playToEnd(ps: Sock[]) {
  const [host] = ps, maf = ps.find(p => p.view.role === 'mafia')!;
  for (const p of ps) p.send({ t: 'night', day: 1, choice: p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled && !o.teammate).seat });
  await Promise.all(ps.map(p => p.until(() => p.view.phase === 'morning' || p.view.phase === 'end', 'morning on every phone')));
  if (host.view.phase === 'end') return;
  host.send({ t: 'startDay' }); await Promise.all(ps.map(p => p.until(() => p.view.phase === 'day', 'day on every phone')));
  host.send({ t: 'startVote', open: false }); await Promise.all(ps.map(p => p.until(() => p.view.phase === 'vote', 'vote on every phone')));
  for (const p of ps) if (p.view.ph === 'vote') p.send({ t: 'vote', choice: p === maf ? 'none' : maf.view.seat, id: p.view.voteId });
  await Promise.all(ps.map(p => p.until(() => p.view.phase === 'end', 'the end on every phone')));
}
const presence = (uid: string) => DB().prepare('SELECT room_code AS code, room_status AS st, room_size AS n, online FROM users WHERE id = ?').bind(uid).first<any>();
/** Polls D1 until `ok` holds (the presence line runs after the broadcast). */
async function eventually(ok: () => Promise<boolean>, what: string) {
  for (let i = 0; i < 300; i++) { if (await ok()) return; await sleep(10); }
  throw new Error('timed out: ' + what);
}
const count = async (sql: string) => (await DB().prepare(sql).first<{ n: number }>())!.n;

describe('AC1 + AC4: a D1 error costs presence, never the game', () => {
  it('with every presence write failing, a game is dealt and played to the end on every phone, and saved', async () => {
    const { ps } = await table(4), [host] = ps;
    await withTrigger(PRESENCE_FAILS, async () => {
      await deal(ps);  // lobby -> game is the first presence write: before Sprint 27 the room stopped telling anyone here
      await playToEnd(ps);
      await host.until(() => host.room.gameId, 'saved');
    });
    expect(await count('SELECT COUNT(*) AS n FROM games')).toBe(1);
  }, 60_000);

  it('with presence failing, a new phone joins and a dropped one rejoins, each with the room and the chat', async () => {
    const { ps, accts, code } = await table(4), [host, b] = ps;
    host.send({ t: 'chat', to: -1, text: 'hi', cid: 'c1' });
    await b.until(() => b.got(m => m.t === 'chat'), 'chat');
    await withTrigger(PRESENCE_FAILS, async () => {
      const late = await account('Late' + Math.random().toString(36).slice(2, 6));
      const l = await room(code, late.token);
      await l.until(() => l.room?.members.length === 5 && l.got(m => m.t === 'chatAll'), 'joined');
      expect(l.got(m => m.t === 'chatAll').msgs.map((x: any) => x.text)).toEqual(['hi']);
      await host.until(() => host.room.members.length === 5, 'the host sees the new phone');
      b.ws.close();
      await host.until(() => host.room.members.find((m: any) => m.uid === accts[1].id)?.online === false, 'b shown offline');
      const back = await room(code, accts[1].token);
      await back.until(() => back.room && back.got(m => m.t === 'chatAll'), 'rejoined');
      await host.until(() => host.room.members.find((m: any) => m.uid === accts[1].id)?.online === true, 'b back online');
    });
  }, 30_000);
});

describe('AC2: presence on its own line, last one wins', () => {
  it('join, join, leave, deal, close: D1 and the friend\'s hub end right, in order', async () => {
    const { ps, accts, code } = await table(4), [host] = ps;
    const extra = await account('Extra' + Math.random().toString(36).slice(2, 6)), friend = await account('Friend' + Math.random().toString(36).slice(2, 6));
    await befriend(accts[0], friend);
    const hubHost = await connect('/v1/hub/ws', accts[0].token), hubFriend = await connect('/v1/hub/ws', friend.token);
    await hubFriend.until(() => hubFriend.got(m => m.t === 'unread'), 'friend hub up');
    await eventually(async () => (await presence(accts[0].id)).online === 1, 'host online');
    const e = await room(code, extra.token);
    await host.until(() => host.room.members.length === 5, 'extra in');
    e.send({ t: 'leave' });
    await host.until(() => host.room.members.length === 4, 'extra left');
    await deal(ps);
    for (const a of accts) await eventually(async () => { const p = await presence(a.id); return p.code === code && p.st === 'game' && p.n === 4; }, 'in the game: ' + a.handle);
    await eventually(async () => (await presence(extra.id)).code === null, 'the leaver is out');
    // the friend's hub heard the host's presence in the order it changed: its last word is "in a game of 4"
    await hubFriend.until(() => { const l = hubFriend.msgs.filter(m => m.t === 'presence' && m.uid === accts[0].id).at(-1); return l?.st === 'game' && l.n === 4; }, 'friend: host in a game of 4');
    host.send({ t: 'close' });
    for (const a of [...accts, extra]) await eventually(async () => (await presence(a.id)).code === null, 'out after close: ' + a.handle);
    await hubFriend.until(() => { const l = hubFriend.msgs.filter(m => m.t === 'presence' && m.uid === accts[0].id).at(-1); return l?.st === ''; }, 'friend: host out');
    void hubHost;
  }, 60_000);
});

describe('AC3: the end is shown at once, its record follows', () => {
  it('the end goes out without a gameId; the next room message has it, and the player\'s rating change is already there', async () => {
    const { ps, accts } = await table(4), [host] = ps;
    await deal(ps);
    await playToEnd(ps);
    await host.until(() => host.room.gameId, 'gameId');
    // the broadcast is events, room, view: the room message just before the first "end" view had no gameId yet
    const endView = host.msgs.findIndex(m => m.t === 'view' && m.view?.phase === 'end');
    const roomBefore = host.msgs.slice(0, endView).filter(m => m.t === 'room').at(-1);
    expect(roomBefore.room.gameId).toBeNull();
    const firstWithId = host.msgs.find(m => m.t === 'room' && m.room.gameId);
    expect(firstWithId.rev).toBeGreaterThan(roomBefore.rev);
    const r = await api('GET', '/v1/ranks/game/' + firstWithId.room.gameId, accts[2].token);
    expect(r.status).toBe(200);
    expect(typeof r.json.change).toBe('number');
  }, 60_000);

  it('"Back to the lobby" the moment the end is shown: the game is saved and rated first, then the lobby', async () => {
    const { ps } = await table(4), [host] = ps;
    await deal(ps);
    await playToEnd(ps);
    host.send({ t: 'lobby' });  // queued behind the save, on the main line
    await host.until(() => host.room.status === 'lobby' && host.view === null, 'back in the lobby');
    expect(await count('SELECT COUNT(*) AS n FROM games')).toBe(1);
    expect(await count('SELECT COUNT(*) AS n FROM rating_changes')).toBe(4);
  }, 60_000);

  it('saving fails once: the end is still shown, and the next change saves it', async () => {
    const { ps } = await table(4), [host, b] = ps;
    await deal(ps);
    await withTrigger(GAMES_FAIL, () => playToEnd(ps));
    await sleep(100);
    expect(host.room.gameId).toBeNull();
    expect(await count('SELECT COUNT(*) AS n FROM games')).toBe(0);
    b.send({ t: 'buzz' });  // any change
    await host.until(() => host.room.gameId, 'saved on the next change');
    expect(await count('SELECT COUNT(*) AS n FROM games')).toBe(1);
  }, 60_000);
});

describe('Quin\'s review', () => {
  it('Q1: saving failed, then the host taps "Back to the lobby" or "Play again": refused while it fails, saved once it works, never lost', async () => {
    const { ps } = await table(4), [host] = ps;
    await deal(ps);
    await withTrigger(GAMES_FAIL, async () => {
      await playToEnd(ps);
      for (const t of ['lobby', 'deal']) {
        host.send({ t });
        await host.until(() => host.msgs.filter(m => m.t === 'err' && m.error === 'server' && m.ref === t).length, 'refused: ' + t);
      }
      expect(host.view.phase).toBe('end');
    });
    host.send({ t: 'lobby' });
    await host.until(() => host.room.status === 'lobby' && host.view === null, 'back in the lobby');
    expect(await count('SELECT COUNT(*) AS n FROM games')).toBe(1);
    expect(await count('SELECT COUNT(*) AS n FROM rating_changes')).toBe(4);
  }, 60_000);

  it('Q2: one member\'s presence write fails mid-job: the room\'s close still clears everyone', async () => {
    const { ps, accts } = await table(4), [host] = ps;
    const one = `CREATE TRIGGER IF NOT EXISTS s27_one BEFORE UPDATE OF room_status ON users WHEN NEW.id = '${accts[2].id}' AND NEW.room_status = 'game'
      BEGIN SELECT RAISE(ABORT, 's27: one write fails'); END`;
    await withTrigger(one, async () => {
      await deal(ps);
      for (const i of [0, 1, 3]) await eventually(async () => (await presence(accts[i].id)).st === 'game', 'in the game ' + i);
      host.send({ t: 'close' });
      for (const a of accts) await eventually(async () => (await presence(a.id)).code === null, 'cleared ' + a.handle);
    });
  }, 30_000);

  it('Q3: leaving room A and joining room B at once: presence ends in B (A\'s late clear-out doesn\'t wipe it)', async () => {
    const [h1, h2, x] = await Promise.all(['A', 'B', 'X'].map(n => account(n + Math.random().toString(36).slice(2, 6))));
    const a = (await api('POST', '/v1/rooms', h1.token)).json.code, b = (await api('POST', '/v1/rooms', h2.token)).json.code;
    for (const [h, c] of [[h1, a], [h2, b]] as const) { const s = await room(c, h.token); await s.until(() => s.room, 'host in'); }
    const inA = await room(a, x.token); await inA.until(() => inA.room, 'x in A');
    await eventually(async () => (await presence(x.id)).code === a, 'x shown in A');
    inA.send({ t: 'leave' });
    const inB = await room(b, x.token); await inB.until(() => inB.room, 'x in B');
    await eventually(async () => (await presence(x.id)).code === b, 'x shown in B');
    await sleep(300);
    expect((await presence(x.id)).code).toBe(b);
  }, 30_000);

  it('R2: room A\'s late writes ("in A", then "out of A") never touch a player who is now in room B', async () => {
    const x = await account('R' + Math.random().toString(36).slice(2, 6)), env = { DB: DB() } as any;
    await DB().prepare("UPDATE users SET room_code = '222222', room_status = 'lobby', room_size = 2 WHERE id = ?").bind(x.id).run();
    await setRoom(env, x.id, '111111', 'game', 5);              // A's queued "in A"
    await setRoom(env, x.id, null, '', 0, '111111');            // A's queued clear-out
    expect(await presence(x.id)).toMatchObject({ code: '222222', st: 'lobby', n: 2 });
    await setRoom(env, x.id, '222222', 'game', 3);              // B's own write still lands
    expect(await presence(x.id)).toMatchObject({ code: '222222', st: 'game', n: 3 });
  });

  it('Q4: "Invite from Home": the host invites the moment the room\'s first message comes, and it goes through', async () => {
    const [h, f] = await Promise.all(['H', 'F'].map(n => account(n + Math.random().toString(36).slice(2, 6))));
    await befriend(h, f);
    const code = (await api('POST', '/v1/rooms', h.token)).json.code, s = await room(code, h.token);
    await s.until(() => s.room, 'room');
    const r = await api('POST', '/v1/invites', h.token, { userId: f.id, code });
    expect(r.status, JSON.stringify(r.json)).toBe(200);
  }, 30_000);
});

describe('AC5: the hub hands back its socket at once', () => {
  it('open then close at once ends offline; two phones, one closes: still online; unread still comes', async () => {
    const a = await account('Hub' + Math.random().toString(36).slice(2, 6));
    for (let i = 0; i < 5; i++) {
      const h = await connect('/v1/hub/ws', a.token);
      h.ws.close();
      await sleep(150);
      await eventually(async () => (await presence(a.id)).online === 0, 'offline after open-close #' + i);
    }
    const p1 = await connect('/v1/hub/ws', a.token), p2 = await connect('/v1/hub/ws', a.token);
    await p1.until(() => p1.got(m => m.t === 'unread'), 'unread on phone 1');
    await p2.until(() => p2.got(m => m.t === 'unread'), 'unread on phone 2');
    await eventually(async () => (await presence(a.id)).online === 1, 'online');
    p1.ws.close();
    await sleep(200);
    expect((await presence(a.id)).online).toBe(1);
    p2.ws.close();
    await eventually(async () => (await presence(a.id)).online === 0, 'offline when the last closes');
  }, 30_000);
});

describe('AC7: the timing line', () => {
  it('names the room, the cause and the two times; nothing about players', () => {
    expect(timing('123456', 'timer', 42, 7)).toEqual({ t: 'room_timing', room: '123456', why: 'timer', toBroadcastMs: 42, afterMs: 7 });
  });
});
