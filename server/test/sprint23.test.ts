// Sprint 23 (1.6.0): All with every role and its gate (E-B12, E-B13); the vote timer (C1: the room wakes for it, who
// hasn't voted abstains, a late vote is refused, a 1.5.0 phone in the room keeps playing). docs/sprint-23-prd.md.
import { beforeEach, describe, expect, it } from 'vitest';
import { runDurableObjectAlarm, runInDurableObject } from 'cloudflare:test';
import { DEFAULT_RULES } from '@mafia/engine';
import { ROLES14_BUILD, ROLES16_BUILD } from '@mafia/protocol';
import { setup } from './helpers.ts';
import { account, api, connect, roomStub, type Sock } from './live.ts';

beforeEach(async () => { await setup(); });

async function table(n: number, builds: number[] = []) {
  const accts = await Promise.all(Array.from({ length: n }, (_, i) => account('V' + (i + 1) + 'x' + Math.random().toString(36).slice(2, 6))));
  const { json } = await api('POST', '/v1/rooms', accts[0].token);
  const players: Sock[] = [];
  for (const [i, a] of accts.entries()) {
    players.push(await connect(`/v1/rooms/${json.code}/ws?v=${builds[i] ?? ROLES16_BUILD}`, a.token));
    await players.at(-1)!.until(() => players.at(-1)!.room, 'room');
  }
  await players[0].until(() => players[0].room?.members.length === n, n + ' members');
  return { players, code: json.code as string };
}
const OFF = { ...DEFAULT_RULES, reveal: false };
async function deal(players: Sock[], mode: string, mafia: number, rules: object = OFF) {
  const [host] = players;
  host.send({ t: 'setup', buzzMax: 3, rules, counts: { mafia, detective: 1 }, mode });
  await host.until(() => host.room.mode === mode && host.room.counts.mafia === mafia, 'setup');
  host.send({ t: 'deal' });
}

describe('All with every role and the 1.6.0 gate', () => {
  it('E-B12: a 1.6.0 host\'s All needs 1.6.0 on every seat; with it, the new deck (the Hunter, Cupid, the Mayor; no Sniper)', async () => {
    expect(ROLES16_BUILD).toBe(100027);
    const old = await table(11, [...Array(10).fill(ROLES16_BUILD), ROLES14_BUILD]);
    await deal(old.players, 'all', 3);
    await old.players[0].until(() => old.players[0].got(m => m.t === 'err' && m.error === 'old_app'), 'old_app');
    const { players } = await table(11);
    await deal(players, 'all', 3);
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    const roles = players.map(p => p.view.role).sort();
    expect(players[1].room.oldAll).toBe(false);  // [Quin Q1] the lobby is told which deck
    expect(roles).toEqual(['bodyguard', 'citizen', 'cupid', 'detective', 'doctor', 'hunter', 'jester', 'mafia', 'mafia', 'mafia', 'mayor']);
  });

  it('E-B13: a 1.5.0 host\'s All is the old deck (the Sniper, the Jester, the Bodyguard), and an older phone may join it', async () => {
    const { players } = await table(11, [100026, ...Array(9).fill(ROLES16_BUILD), ROLES14_BUILD]);
    await deal(players, 'all', 3);
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    const roles = new Set(players.map(p => p.view.role));
    expect(players[1].room.oldAll).toBe(true);  // [Quin Q1] a 1.6.0 guest's lobby shows the old deck
    expect(roles.has('sniper') && roles.has('jester') && roles.has('bodyguard')).toBe(true);
    expect(roles.has('hunter') || roles.has('cupid')).toBe(false);
  });
});

describe('the vote timer (C1)', () => {
  it('the room wakes when it runs out: who hasn\'t voted abstains, the vote is counted, a late vote is refused; a 1.5.0 phone plays on (E-V1, E-V5)', async () => {
    const { players, code } = await table(5, [ROLES16_BUILD, ROLES16_BUILD, ROLES16_BUILD, ROLES16_BUILD, 100026]);
    const [host] = players, stub = roomStub(code);
    await deal(players, 'classic', 1, { ...OFF, voteT: 30, skip: false });
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    host.send({ t: 'start' });
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'night', 'night')));
    // the Mafia hit whoever the Doctor protects: nobody dies
    const doc = players.find(p => p.view.role === 'doctor')!, target = doc.view.night.opts.find((o: any) => !o.disabled && o.seat !== players.find(p => p.view.role === 'mafia')!.view.seat).seat;
    for (const p of players) {
      const no = p.view.night, choice = p.view.role === 'mafia' || p.view.role === 'doctor' ? target : no.key === 'none' ? null : no.opts.find((o: any) => !o.disabled).seat;
      p.send({ t: 'night', day: 1, choice });
    }
    await host.until(() => host.view.phase === 'morning', 'morning');
    host.send({ t: 'startDay' }); await host.until(() => host.view.phase === 'day', 'day');
    host.send({ t: 'startVote', open: false });
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'vote', 'vote')));
    const end = host.view.timer?.end;
    expect(end).toBeGreaterThan(Date.now() + 20e3); expect(end).toBeLessThanOrEqual(Date.now() + 31e3);
    expect(await runInDurableObject(stub, (_o, s) => s.storage.getAlarm())).toBe(end);  // the wake-up is the vote's end
    players[1].send({ t: 'vote', choice: 'none', id: players[1].view.voteId });
    await host.until(() => host.view.progress?.done === 1, 'one vote');
    // the 30 s pass
    await runInDurableObject(stub, async (_o, s) => {
      const st = await s.storage.get<any>('room'); st.game.vote.endsAt = Date.now() - 1; await s.storage.put('room', st); await s.storage.setAlarm(Date.now());
    });
    expect(await runDurableObjectAlarm(stub)).toBe(true);
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'verdict', 'verdict')));
    expect(host.view.result.k).toBe('skipped');
    const late = players[2];
    late.send({ t: 'vote', choice: 'none', id: late.view.voteId ?? 1 });
    await late.until(() => late.got(m => m.t === 'err'), 'the late vote is refused');
    expect(players[4].view.phase).toBe('verdict');  // the 1.5.0 phone got the result
    host.send({ t: 'nextNight' });
    await players[4].until(() => players[4].view.phase === 'night', 'and plays on');
  }, 30_000);

  it('[Quin Q7] a vote after the end, before the alarm fires: the vote closes first and the late vote does not count', async () => {
    const { players, code } = await table(4);
    const [host] = players, stub = roomStub(code);
    await deal(players, 'classic', 1, { ...OFF, voteT: 30, skip: false });
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    host.send({ t: 'start' }); await Promise.all(players.map(p => p.until(() => p.view?.phase === 'night', 'night')));
    const doc = players.find(p => p.view.role === 'doctor')!, target = doc.view.night.opts.find((o: any) => !o.disabled && o.seat !== players.find(p => p.view.role === 'mafia')!.view.seat).seat;
    for (const p of players) p.send({ t: 'night', day: 1, choice: p.view.role === 'mafia' || p.view.role === 'doctor' ? target : p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled).seat });
    await host.until(() => host.view.phase === 'morning', 'morning');
    host.send({ t: 'startDay' }); await host.until(() => host.view.phase === 'day', 'day');
    host.send({ t: 'startVote', open: true }); await Promise.all(players.map(p => p.until(() => p.view?.phase === 'vote', 'vote')));
    await runInDurableObject(stub, async (_o, s) => { const st = await s.storage.get<any>('room'); st.game.vote.endsAt = Date.now() - 1; await s.storage.put('room', st); });
    const p1 = players[1], other = (p1.view.voteOpts as any[]).find(o => !o.disabled).seat;
    p1.send({ t: 'vote', choice: other, id: p1.view.voteId });
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'verdict', 'verdict')));
    expect(host.view.result.k).toBe('skipped');  // nobody's vote counted, the late one neither
  });

  it('no vote timer: the vote waits, and the room stays asleep', async () => {
    const { players, code } = await table(4);
    const [host] = players;
    await deal(players, 'classic', 1, { ...OFF, skip: false });
    await Promise.all(players.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    host.send({ t: 'start' }); await Promise.all(players.map(p => p.until(() => p.view?.phase === 'night', 'night')));
    const doc = players.find(p => p.view.role === 'doctor')!, target = doc.view.night.opts.find((o: any) => !o.disabled && o.seat !== players.find(p => p.view.role === 'mafia')!.view.seat).seat;
    for (const p of players) p.send({ t: 'night', day: 1, choice: p.view.role === 'mafia' || p.view.role === 'doctor' ? target : p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled).seat });
    await host.until(() => host.view.phase === 'morning', 'morning');
    host.send({ t: 'startDay' }); await host.until(() => host.view.phase === 'day', 'day');
    host.send({ t: 'startVote', open: false }); await host.until(() => host.view.phase === 'vote', 'vote');
    expect(host.view.timer).toBeNull();
    expect(await runInDurableObject(roomStub(code), (_o, s) => s.storage.getAlarm())).toBeGreaterThan(Date.now() + 3600e3);
  });

  it('the setup takes only the offered lengths', async () => {
    const { players } = await table(4);
    players[0].send({ t: 'setup', buzzMax: 3, rules: { ...OFF, voteT: 45 }, counts: { mafia: 1, detective: 0 }, mode: 'classic' });
    await players[0].until(() => players[0].got(m => m.t === 'err'), 'refused');
  });
});
