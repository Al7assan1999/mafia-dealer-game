// 1.7.2: the admin replies to a suggestion or a problem (migration 0018): the player sees it under "My messages" and
// gets a push; only the admin can reply; a second reply replaces the first.
import { describe, expect, it } from 'vitest';
import { setup } from './helpers.ts';
import { DB } from './live.ts';

const info = { app: '1.7.2', build: 100032, lang: 'ar', os: 'Android 14' };

describe('replying to a suggestion', () => {
  it('the admin replies: the player sees the reply and is pushed (once per reply); it stays open until marked done', async () => {
    const t = await setup(), admin = await t.user('Boss'), sami = await t.user('Sami');
    t.env.ADMIN_IDS = admin.id;
    await t.call('PUT', '/v1/me/push', { token: sami.token, body: { token: 'tok-sami-0123456789abcdef', lang: 'en' } });
    await t.call('POST', '/v1/feedback', { token: sami.token, body: { kind: 'idea', text: 'Please add a Medium role', info } });
    const id = (await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0].id;
    expect((await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0]).toMatchObject({ reply: null, repliedAt: null });
    expect((await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: sami.token, body: { text: 'Thanks!' } })).status).toBe(403);  // not the admin
    expect((await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: '   ' } })).status).toBe(400);
    expect((await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: 'x'.repeat(501) } })).status).toBe(400);
    expect((await t.call('POST', '/v1/admin/feedback/nope/reply', { token: admin.token, body: { text: 'Hi' } })).status).toBe(404);
    expect((await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: 'Good idea, it is on the list.' } })).status).toBe(200);
    expect(t.pushes.at(-1)).toMatchObject({ token: 'tok-sami-0123456789abcdef', body: 'We replied to your suggestion. Tap to read it.', data: { kind: 'feedback_reply', id } });
    const mine = (await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0];
    expect(mine).toMatchObject({ status: 'read', reply: 'Good idea, it is on the list.' });  // 1.7.4: a reply isn't "done" (Alhassan)
    expect(mine.repliedAt).toBeGreaterThan(0);
    // a second reply replaces the first and pushes again
    t.clock.t += 1000;
    await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: 'It is in the next update.' } });
    expect((await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0].reply).toBe('It is in the next update.');
    expect(t.pushes.filter(p => p.data.kind === 'feedback_reply')).toHaveLength(2);
    expect(t.pushes.filter(p => p.data.kind === 'feedback_done')).toHaveLength(0);
    // the admin sees it too, and another player never sees it
    expect((await t.call('GET', '/v1/admin/feedback/' + id, { token: admin.token })).json).toMatchObject({ reply: 'It is in the next update.' });
  });

  it('1.7.4: a conversation: the player answers the team, the admin sees it as new, replies again and marks it done', async () => {
    const t = await setup(), admin = await t.user('Boss'), sami = await t.user('Sami'), ali = await t.user('Ali');
    t.env.ADMIN_IDS = admin.id;
    await t.call('POST', '/v1/feedback', { token: sami.token, body: { kind: 'problem', text: 'The vote timer froze on me', info } });
    const id = (await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0].id;
    expect((await t.call('POST', `/v1/feedback/${id}/reply`, { token: sami.token, body: { text: 'Any news?' } })).status).toBe(400);  // nothing to answer yet
    await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: 'Which phone?' } });
    t.clock.t += 1000;
    expect((await t.call('POST', `/v1/feedback/${id}/reply`, { token: ali.token, body: { text: 'Not mine' } })).status).toBe(404);  // someone else's
    expect((await t.call('POST', `/v1/feedback/${id}/reply`, { token: sami.token, body: { text: '  ' } })).status).toBe(400);
    expect((await t.call('POST', `/v1/feedback/${id}/reply`, { token: sami.token, body: { text: 'A Galaxy A15' } })).status).toBe(200);
    const box = (await t.call('GET', '/v1/admin/feedback', { token: admin.token })).json;
    expect(box.items[0]).toMatchObject({ status: 'new', thread: [{ by: 'team', text: 'Which phone?' }, { by: 'player', text: 'A Galaxy A15' }] });
    expect(box.unread).toBe(1);
    t.clock.t += 1000;
    await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: 'Fixed in 1.7.4' } });
    expect((await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0]).toMatchObject({ status: 'read', reply: 'Fixed in 1.7.4' });
    expect((await t.call('POST', `/v1/admin/feedback/${id}`, { token: admin.token, body: { status: 'done' } })).status).toBe(200);
    const mine = (await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0];
    expect(mine.status).toBe('done');
    expect(mine.thread.map((m: any) => m.by)).toEqual(['team', 'player', 'team']);
    expect(t.pushes.filter(p => p.data.kind === 'feedback_done')).toHaveLength(0);  // Sami has no push token here; the push itself is sprint19's test
    // [Quin Q7] the admin looks, the player answers, the admin empties what he saw: the answer and its message stay
    const seen = Math.max(...(await t.call('GET', '/v1/admin/feedback', { token: admin.token })).json.items.map((x: any) => x.updated));
    t.clock.t += 1000;
    await t.call('POST', `/v1/feedback/${id}/reply`, { token: sami.token, body: { text: 'Still there on 1.7.4' } });
    expect((await t.call('DELETE', '/v1/admin/feedback?upto=' + seen, { token: admin.token })).json).toEqual({ deleted: 0 });
    // [Quin Q14] a conversation isn't a suggestion waiting: Sami can still send new ones
    expect((await t.call('GET', '/v1/feedback', { token: sami.token })).json.blocked).toBeNull();
    // [Quin Q12] 500 control characters can't push the thread over the column's size (refused, never a 500)
    for (let i = 0; i < 12; i++) await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: '\u0001'.repeat(500) } });
    expect((await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: '\u0001'.repeat(500) } })).status).toBe(429);
    // a full thread refuses more
    await DB().prepare('UPDATE feedback SET thread = ? WHERE id = ?').bind(JSON.stringify(Array.from({ length: 30 }, () => ({ by: 'team', text: 'x', at: 1 }))), id).run();
    expect((await t.call('POST', `/v1/feedback/${id}/reply`, { token: sami.token, body: { text: 'one more' } })).status).toBe(429);
  });
});
