// [S22, Quin Q10] the load test: one whole 8-player online game in the Worker runtime, counting what Cloudflare bills.
// Every message a phone sends wakes the room once (a Durable Object request); the room's own wake-ups are counted from
// its alarm after every step (1.5.0: none during the game but the night timer). The numbers go in the sprint report.
import { describe, expect, it } from 'vitest';
import { DEFAULT_RULES } from '@mafia/engine';
import { ROLES14_BUILD } from '@mafia/protocol';
import { runInDurableObject } from 'cloudflare:test';
import { setup } from './helpers.ts';
import { account, api, connect, roomStub, type Sock } from './live.ts';

describe('load: one whole online game', () => {
  it('8 phones, Classic, to the end: messages per game, and no wake-up of the room\'s own before the 12-hour close', async () => {
    await setup();
    const accts = await Promise.all(Array.from({ length: 8 }, (_, i) => account('Load' + i + Math.random().toString(36).slice(2, 6))));
    const { json } = await api('POST', '/v1/rooms', accts[0].token);
    const ps: Sock[] = [];
    let sent = 0;
    for (const a of accts) { const p = await connect(`/v1/rooms/${json.code}/ws?v=${ROLES14_BUILD}`, a.token); await p.until(() => p.room, 'room'); ps.push(p); }
    const send = (p: Sock, m: object) => { sent++; p.send(m); };
    const [host] = ps, soon: number[] = [];
    const look = async () => { const a = await runInDurableObject(roomStub(json.code), (_o, s) => s.storage.getAlarm()); if (a && a < Date.now() + 3600e3) soon.push(a); };
    await host.until(() => host.room.members.length === 8, 'eight');
    send(host, { t: 'setup', buzzMax: 3, rules: { ...DEFAULT_RULES, nightT: 0, reveal: false }, counts: { mafia: 2, detective: 1 }, mode: 'classic' });
    await host.until(() => host.room.counts.mafia === 2, 'setup');
    send(host, { t: 'deal' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'deal', 'deal')));
    send(host, { t: 'start' }); await Promise.all(ps.map(p => p.until(() => p.view?.phase === 'night', 'night')));
    let days = 0;
    while (host.view.phase !== 'end' && days < 12) {
      if (host.view.phase === 'night') {
        const d = host.view.day;
        for (const p of ps) if (p.view.ph === 'night') send(p, { t: 'night', day: d, choice: p.view.night.key === 'none' ? null : p.view.night.opts.find((o: any) => !o.disabled).seat });
        await host.until(() => host.view.phase !== 'night', 'the night ends');
      } else if (host.view.phase === 'morning') { send(host, { t: 'startDay' }); await host.until(() => host.view.phase !== 'morning', 'day'); }
      else if (host.view.phase === 'day') {
        send(host, { t: 'startVote', open: false }); await host.until(() => host.view.phase === 'vote', 'vote');
        const alive = host.view.roster.map((r: any, i: number) => (r.alive ? i : -1)).filter((i: number) => i >= 0);
        for (const p of ps) if (p.view.ph === 'vote') send(p, { t: 'vote', choice: alive.find((i: number) => i !== p.view.seat), id: host.view.voteId });
        await host.until(() => host.view.phase !== 'vote', 'the verdict'); days++;
      } else if (host.view.phase === 'verdict') { send(host, { t: 'nextNight' }); await host.until(() => host.view.phase !== 'verdict', 'night'); }
      await look();
    }
    expect(host.view.phase).toBe('end');
    expect(soon, 'no wake-up of its own during the game (no night timer here)').toEqual([]);
    console.log(`[load] one 8-phone game, ${days} days: ${sent} messages from the phones (+8 connections), 0 wake-ups of the room's own`);
    expect(sent).toBeLessThan(200);
  }, 60_000);
});
