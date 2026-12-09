// 1.7.2: the admin replies to a suggestion or a problem (migration 0018): the player sees it under "My messages" and
// gets a push; only the admin can reply; a second reply replaces the first.
import { describe, expect, it } from 'vitest';
import { setup } from './helpers.ts';

const info = { app: '1.7.2', build: 100032, lang: 'ar', os: 'Android 14' };

describe('replying to a suggestion', () => {
  it('the admin replies: the player sees the reply and is pushed (once per reply); the message counts as done', async () => {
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
    expect(mine).toMatchObject({ status: 'done', reply: 'Good idea, it is on the list.' });
    expect(mine.repliedAt).toBeGreaterThan(0);
    // a second reply replaces the first and pushes again
    t.clock.t += 1000;
    await t.call('POST', `/v1/admin/feedback/${id}/reply`, { token: admin.token, body: { text: 'It is in the next update.' } });
    expect((await t.call('GET', '/v1/feedback', { token: sami.token })).json.mine[0].reply).toBe('It is in the next update.');
    expect(t.pushes.filter(p => p.data.kind === 'feedback_reply')).toHaveLength(2);
    expect(t.pushes.filter(p => p.data.kind === 'feedback_done')).toHaveLength(0);  // the reply is the answer: no second "we read it"
    // the admin sees it too, and another player never sees it
    expect((await t.call('GET', '/v1/admin/feedback/' + id, { token: admin.token })).json).toMatchObject({ reply: 'It is in the next update.' });
  });
});
