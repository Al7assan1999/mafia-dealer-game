// [S29] me.pos: my 1-based place on the same board (mode, season, scope, ranked and shown rules, same order), or null.
import { describe, expect, it } from 'vitest';
import { seasonOf } from '@mafia/engine';
import { setup } from './helpers.ts';
import { befriend, DB } from './live.ts';

async function seed(rows: [string, number, number][]) {
  const db = DB(), s = seasonOf(1_800_000_000_000);
  await db.batch(rows.flatMap(([uid, rating, games]) => [['*', 'all'], ['*', s]].map(([mode, season]) =>
    db.prepare('INSERT INTO ratings (uid, mode, season, rating, games, wins) VALUES (?, ?, ?, ?, ?, ?)').bind(uid, mode, season, rating, games, 0))));
}
const pos = async (t: Awaited<ReturnType<typeof setup>>, tok: string, q = 'scope=global&season=all') => (await t.call('GET', `/v1/ranks?${q}`, { token: tok })).json.me.pos;

describe('my position on the board', () => {
  it('1st; ties on rating broken by games; under 10 games: null; hidden: null', async () => {
    const t = await setup(), a = await t.user('Posa'), b = await t.user('Posb'), c = await t.user('Posc'), d = await t.user('Posd'), e = await t.user('Pose');
    await seed([[a.id, 1300, 10], [b.id, 1200, 20], [c.id, 1200, 30], [d.id, 1500, 9]]);
    expect(await pos(t, a.token)).toBe(1);
    expect(await pos(t, c.token)).toBe(2);  // tied with b on rating, more games: ahead
    expect(await pos(t, b.token)).toBe(3);
    expect(await pos(t, d.token)).toBeNull();  // 9 games
    expect(await pos(t, e.token)).toBeNull();  // no row at all
    await DB().prepare('UPDATE users SET on_board = 0 WHERE id = ?').bind(a.id).run();
    expect(await pos(t, a.token)).toBeNull();  // hidden
    expect(await pos(t, c.token)).toBe(1);
  });
  it('below the 100 rows the board returns: still counted; Friends counts only friends', async () => {
    const t = await setup(), me = await t.user('Posme'), f = await t.user('Posf'), g = await t.user('Posg');
    const many = Array.from({ length: 105 }, (_, i) => ({ id: crypto.randomUUID(), i }));
    await DB().batch(many.map(m => DB().prepare('INSERT INTO users (id, handle, display, created_at) VALUES (?, ?, ?, 0)').bind(m.id, `bulk${m.i}`, `Bulk${m.i}`)));
    await seed([...many.map(m => [m.id, 1400 + m.i, 12] as [string, number, number]), [me.id, 1100, 12], [f.id, 1300, 12], [g.id, 1250, 12]]);
    const j = (await t.call('GET', '/v1/ranks?scope=global&season=all', { token: me.token })).json;
    expect(j.rows).toHaveLength(100);
    expect(j.me.pos).toBe(105 + 2 + 1);  // 105 bulk, f and g ahead of me
    await befriend(me, f);
    expect(await pos(t, me.token, 'scope=friends&season=all')).toBe(2);  // only f is ahead
    expect(await pos(t, me.token, 'scope=global&season=current')).toBe(108);  // the season board, same order
    expect(await pos(t, g.token, 'scope=friends&season=all')).toBe(1);  // g has no friends: only me on it
  });
  it('[Quin Q4] an exact tie (same rating and games): pos is the row number, on the board and past it', async () => {
    const t = await setup(), a = await t.user('Tiea'), b = await t.user('Tieb');
    await seed([[a.id, 1200, 15], [b.id, 1200, 15]]);
    for (const u of [a, b]) {
      const j = (await t.call('GET', '/v1/ranks?scope=global&season=all', { token: u.token })).json;
      expect(j.me.pos).toBe(j.rows.findIndex((r: { uid: string }) => r.uid === u.id) + 1);
    }
    const many = Array.from({ length: 100 }, (_, i) => ({ id: crypto.randomUUID(), i }));
    await DB().batch(many.map(m => DB().prepare('INSERT INTO users (id, handle, display, created_at) VALUES (?, ?, ?, 0)').bind(m.id, `tbulk${m.i}`, `Tbulk${m.i}`)));
    await seed(many.map(m => [m.id, 1300, 12] as [string, number, number]));
    const [pa, pb] = [await pos(t, a.token), await pos(t, b.token)];  // both past the 100 rows now
    expect([pa, pb].sort()).toEqual([101, 102]);
  });
});
