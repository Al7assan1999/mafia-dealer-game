// Room chat rules (ported from the old app's host): Everyone + 1:1 by chat handle (cn), out players only reach out
// players, reactions, replies, @mentions, edits for 15 minutes, rate limits, the last 50 per conversation.
// Kept in the room's storage and deleted with the room.
import { CHAT_EDIT_MS, CHAT_KEEP, EVERYONE, type ChatMsg } from '@mafia/protocol';

/** clips: the messages whose voice clip the room keeps, oldest first (VOICE_KEEP at most). gone: a deleted message's
 *  text, kept for a report and never sent to a phone (until it drops out of the last 50). */
export interface ChatState { seq: number; msgs: ChatMsg[]; sent: Record<number, number[]>; rxs: Record<number, number[]>; clips?: number[]; gone?: Record<number, string> }
export const newChat = (): ChatState => ({ seq: 0, msgs: [], sent: {}, rxs: {} });
/** Who is in the room (cns) and who is out of the running game (dead seats). */
export interface Who { members: Set<number>; outs: Set<number> }

const SEND_MAX = 8, RX_MAX = 20, WINDOW = 10e3;
const conv = (m: { from: number; to: number }) => (m.to === EVERYONE ? 'all' : [m.from, m.to].sort((a, b) => a - b).join(':'));

/** Can `viewer` see this message? Out players' Everyone messages reach only out players. */
export const canSee = (m: ChatMsg, viewer: number, w: Who) =>
  m.to === EVERYONE ? !m.outOnly || w.outs.has(viewer) : viewer === m.from || viewer === m.to;

/** Within the rate limit? (records the hit) */
function rate(log: Record<number, number[]>, who: number, max: number, now: number) {
  const recent = (log[who] || []).filter(t => now - t < WINDOW);
  if (recent.length >= max) { log[who] = recent; return false; }
  log[who] = [...recent, now]; return true;
}

export type ChatResult = { ok: true; msg: ChatMsg; mentions: number[] } | { ok: false; error: string };

export function send(s: ChatState, w: Who, from: number, inp: { to: number; text: string; reply?: number; mentions?: number[]; voice?: number }, now: number): ChatResult {
  const { to, text } = inp, out = w.outs.has(from);
  if (to !== EVERYONE && (!w.members.has(to) || to === from)) return { ok: false, error: 'to' };
  if (out && to !== EVERYONE && !w.outs.has(to)) return { ok: false, error: 'out' };  // out players reach only out players
  const m: ChatMsg = { id: 0, from, to, text, at: now };
  if (inp.voice) m.voice = inp.voice;
  if (out && to === EVERYONE) m.outOnly = true;
  if (inp.reply != null) {
    const r = s.msgs.find(x => x.id === inp.reply);
    if (!r || r.deleted || conv(r) !== conv(m) || !canSee(r, from, w)) return { ok: false, error: 'reply' };
    m.reply = r.id;
  }
  const mentions = [...new Set(inp.mentions || [])].filter(c => c !== from && w.members.has(c) && canSee(m, c, w));
  if ((inp.mentions || []).some(c => !mentions.includes(c) && c !== from)) return { ok: false, error: 'mention' };
  if (mentions.length) m.mentions = mentions;
  if (!rate(s.sent, from, SEND_MAX, now)) return { ok: false, error: 'slow_down' };
  m.id = ++s.seq;
  s.msgs.push(m);
  const same = s.msgs.filter(x => conv(x) === conv(m));
  if (same.length > CHAT_KEEP) {
    const drop = new Set(same.slice(0, same.length - CHAT_KEEP).map(x => x.id));
    s.msgs = s.msgs.filter(x => !drop.has(x.id));
    for (const id of drop) delete s.gone?.[id];
  }
  return { ok: true, msg: m, mentions };
}

/** Toggles a reaction: one per player per message (picking another replaces it). Out players react only to what only
 *  out players see (their Everyone messages, 1:1 with outs). */
export function react(s: ChatState, w: Who, who: number, id: number, rx: number, now: number): ChatResult {
  const m = s.msgs.find(x => x.id === id);
  if (!m || m.deleted || !canSee(m, who, w)) return { ok: false, error: 'not_found' };
  if (w.outs.has(who) && m.to === EVERYONE && !m.outOnly) return { ok: false, error: 'out' };
  if (!rate(s.rxs, who, RX_MAX, now)) return { ok: false, error: 'slow_down' };
  const rxs = (m.rx ||= {}), had = rxs[rx]?.includes(who);
  for (const k of Object.keys(rxs) as unknown as number[]) { rxs[k] = rxs[k].filter(c => c !== who); if (!rxs[k].length) delete rxs[k]; }
  if (!had) rxs[rx] = [...(rxs[rx] || []), who];
  if (!Object.keys(rxs).length) delete m.rx;
  return { ok: true, msg: m, mentions: [] };
}

/** Edits my own text message within 15 minutes (a voice message can't be edited). */
export function edit(s: ChatState, who: number, id: number, text: string, now: number): ChatResult {
  const m = s.msgs.find(x => x.id === id);
  if (!m || m.from !== who || m.voice || m.deleted) return { ok: false, error: 'not_found' };
  if (now - m.at > CHAT_EDIT_MS) return { ok: false, error: 'too_late' };
  m.text = text; m.edited = true;
  return { ok: true, msg: m, mentions: [] };
}

/** 1.7.4: deletes my own message for everyone, any time while the room lasts. It stays as "deleted" (replies to it
 *  still make sense); its reactions and mentions go. [Quin Q1] its text and clip stay in the room, never sent to a
 *  phone, so a report still has them. */
export function del(s: ChatState, who: number, id: number): ChatResult {
  const m = s.msgs.find(x => x.id === id);
  if (!m || m.from !== who || m.deleted) return { ok: false, error: 'not_found' };
  (s.gone ||= {})[id] = m.text;
  for (const k of ['rx', 'mentions', 'edited', 'voice'] as const) delete m[k];
  m.text = '🚫'; m.deleted = true;
  return { ok: true, msg: m, mentions: [] };
}
