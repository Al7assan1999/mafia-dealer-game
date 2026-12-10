// Live messages: the room socket (/v1/rooms/:code/ws) and the hub socket (/v1/hub/ws).
// Sockets authenticate with the subprotocols ['mafia.v1', <session token>].
import { z } from 'zod';
import type { Counts, GameEvent, Mode, PublicView, Role, Rules, SeatView } from '@mafia/engine';
import type { Avatar } from './index.ts';

export const SUBPROTOCOL = 'mafia.v1';
export const CHAT_RX = 30, CHAT_MAX = 200, CHAT_KEEP = 50, CHAT_EDIT_MS = 15 * 60e3;
/** 1.7.4: a voice message: up to a minute, an AAC clip (the phone asks for 24 kbit/s mono; some encoders give ~32).
 *  [Quin Q2, Q9] its size is held to its length (5 bytes a ms + 4 KB), and a room keeps the newest VOICE_KEEP clips. */
export const VOICE_MS = 60e3, VOICE_BYTES = 320_000, VOICE_KEEP = 60;
/** [Quin Q2] a clip the phone could have made: an MP4 file (its "ftyp" box at bytes 4–8), no bigger than its length allows. */
export const clipOk = (b64: string, ms: number) => Math.floor(b64.length * 3 / 4) <= ms * 5 + 4096 && String.fromCharCode(...head9(b64).slice(4, 8)) === 'ftyp';
const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
/** The first 9 bytes of base64 (no atob here: this package runs in the Worker and in Node). */
const head9 = (b64: string) => [0, 4, 8].flatMap(i => {
  const n = [...b64.slice(i, i + 4).padEnd(4, 'A')].reduce((a, c) => a * 64 + Math.max(0, B64.indexOf(c)), 0);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
});
export const EVERYONE = -1;
/** The first app build every table needs: 1.1.0 (release run 19). An older app can't be dealt into any game
 *  (his rulings: Sprint 17 for 1.0.0, Sprint 18 for 1.1.0, which knows the Bodyguard and the new night rules). */
export const MODES_BUILD = 100019;
/** 1.3.0 (release run 23): the first build that knows the Hunter, the Mayor, the Framer and the Watcher. Avenger and
 *  Shadows deal only when every seat is on it; the other modes still play with 1.1.0+ phones. */
export const ROLES13_BUILD = 100023;
export const NEW_MODES = ['avenger', 'shadows'];
/** 1.4.0 (release run 25): the first build that knows the Serial Killer, Cupid and the Silencer, and the new endings.
 *  Lovers and Lone Wolves deal only when every seat is on it. */
export const ROLES14_BUILD = 100025;
export const MODES14 = ['lovers', 'lonewolves'];
/** 1.6.0 (release run 27): the first build that knows All with every role (the Framer, the Silencer, Cupid and the
 *  Serial Killer in one game, rv 4). A 1.6.0 host's All deals only when every seat is on it; an older host's All is
 *  the old deck, which every phone knows (docs/sprint-23-prd.md E-B12, E-B13). */
export const ROLES16_BUILD = 100027;
export const ModeIn = z.enum(['classic', 'sniper', 'jester', 'bodyguard', 'all', 'avenger', 'shadows', 'lovers', 'lonewolves']);

const seat = z.number().int().min(0).max(19);
const cn = z.number().int().min(EVERYONE).max(999);
/** The table rules as a phone sends them (room setup, saved setup). */
export const RulesIn = z.object({
  skip: z.boolean(), norep: z.boolean(), saverev: z.boolean(), decoy: z.boolean(), self: z.boolean(), rep: z.boolean(),
  reveal: z.boolean(), timer: z.number().int().min(30).max(900), nightT: z.union([z.literal(0), z.literal(30), z.literal(45), z.literal(60), z.literal(90), z.literal(120), z.literal(180)]),
  ghost: z.boolean(), skipVote: z.boolean(),
  tieSkip: z.literal(true).optional(),  // always on for new games; phones may send it, never switch it off
  voteT: z.union([z.literal(0), z.literal(30), z.literal(60), z.literal(90), z.literal(120)]).optional(),  // 1.6.0: the vote timer (an older phone sends none: off)
}).strict();

/** Everything a phone may send to its room. Seats come from the session, never from the message. */
export const RoomIn = z.discriminatedUnion('t', [
  // host
  z.object({ t: z.literal('setup'), rules: RulesIn, counts: z.object({ mafia: z.number().int().min(1).max(10), detective: z.number().int().min(0).max(1) }).strict(), buzzMax: z.number().int().min(0).max(20),
    kick: z.enum(['lobby', 'any']).optional(),  // S9-4: the host's kick rule (Settings)
    mode: ModeIn.optional(),                    // 1.0.0; an older host sends none: Classic
    bodyguard: z.boolean().optional() }).strict(),  // 1.1.0: the Sniper and Jester modes' optional Bodyguard
  z.object({ t: z.literal('deal') }).strict(),          // deal roles (also Play again after the end)
  z.object({ t: z.literal('start') }).strict(),         // begin without waiting for everyone's "ready"
  z.object({ t: z.literal('startDay') }).strict(),
  z.object({ t: z.literal('timer'), op: z.enum(['start', 'pause', 'reset', 'add']), sec: z.number().int().min(1).max(3600).optional() }).strict(),
  z.object({ t: z.literal('startVote'), open: z.boolean() }).strict(),
  z.object({ t: z.literal('nextNight') }).strict(),
  z.object({ t: z.literal('continue') }).strict(),      // skip the turns of players who are offline
  z.object({ t: z.literal('kick'), uid: z.string().max(64) }).strict(),
  z.object({ t: z.literal('unmute'), uid: z.string().max(64) }).strict(),
  z.object({ t: z.literal('ping') }).strict(),          // buzz every phone
  z.object({ t: z.literal('mark'), valid: z.boolean() }).strict(),  // the finished game counts in stats or not
  z.object({ t: z.literal('lobby') }).strict(),         // back to the lobby after the end
  z.object({ t: z.literal('close') }).strict(),
  // players (the host is a player too)
  z.object({ t: z.literal('ready'), deal: z.number().int() }).strict(),
  z.object({ t: z.literal('night'), choice: z.union([seat, z.literal('skip'), z.null()]), day: z.number().int(),
    frame: z.union([seat, z.null()]).optional(), reveal: z.boolean().optional(),  // 1.3.0: the Framer's frame; a Mayor's reveal
    pair: seat.optional(), silence: z.union([seat, z.null()]).optional() }).strict(),  // 1.4.0: Cupid's second lover; the Silencer's pick
  z.object({ t: z.literal('hunt'), choice: z.union([seat, z.null()]) }).strict(),  // 1.3.0: the dead Hunter's shot, or hold fire
  z.object({ t: z.literal('reveal') }).strict(),                                   // 1.3.0: a Mayor reveals himself
  z.object({ t: z.literal('vote'), choice: z.union([seat, z.literal('none')]), id: z.number() }).strict(),
  z.object({ t: z.literal('buzz') }).strict(),
  z.object({ t: z.literal('leave') }).strict(),
  // chat
  z.object({ t: z.literal('chat'), to: cn, text: z.string().trim().min(1).max(CHAT_MAX), reply: z.number().int().optional(), mentions: z.array(cn).max(10).optional(), cid: z.string().max(40) }).strict(),
  // 1.7.4: a voice message (base64 AAC); the room keeps the clip and hands it out on request (voiceGet -> voiceData)
  z.object({ t: z.literal('voice'), to: cn, ms: z.number().int().min(300).max(VOICE_MS), data: z.string().min(4).max(Math.ceil(VOICE_BYTES / 3) * 4).regex(/^[A-Za-z0-9+/]+={0,2}$/), reply: z.number().int().optional(), cid: z.string().max(40) }).strict(),
  z.object({ t: z.literal('voiceGet'), id: z.number().int() }).strict(),
  z.object({ t: z.literal('react'), id: z.number().int(), rx: z.number().int().min(0).max(CHAT_RX - 1) }).strict(),
  z.object({ t: z.literal('edit'), id: z.number().int(), text: z.string().trim().min(1).max(CHAT_MAX) }).strict(),
  z.object({ t: z.literal('del'), id: z.number().int() }).strict(),  // 1.7.4: delete my own message for everyone
]);
export type RoomIn = z.infer<typeof RoomIn>;

export interface RoomMember { uid: string; cn: number; display: string; handle: string | null; avatar: Avatar; online: boolean; host: boolean; ready: boolean; muted: boolean; seat: number | null; v: number | null }  // v: app build
export interface RoomInfo {
  code: string; members: RoomMember[]; rules: Rules; counts: Counts; mode: Mode; bodyguard: boolean; buzzMax: number; kick: 'lobby' | 'any';
  oldAll?: boolean;  // 1.6.0 [Quin Q1]: All here deals the old deck (the setup came from a phone before 1.6.0)
  status: 'lobby' | 'game'; deal: number; gameId: string | null; valid: boolean | null;
}
export interface ChatMsg { id: number; from: number; to: number; text: string; at: number; reply?: number; mentions?: number[]; rx?: Record<number, number[]>; edited?: true; outOnly?: true; voice?: number; deleted?: true }  // voice: a voice message's length (ms), text '🎤' for older apps; deleted: text '🚫', nothing else kept

/** Everything the room sends a phone. `rev` only grows within a room: reconnect with `?rev=<the last one seen>` to get
 *  the events missed meanwhile (or `missed` when there were too many: just show the current view). */
export type RoomOut =
  | { t: 'room'; rev: number; now: number; room: RoomInfo; me: { uid: string; cn: number; host: boolean } }  // now: the server's clock (ms)
  | { t: 'view'; rev: number; view: SeatView | PublicView | null }
  | { t: 'events'; rev: number; events: GameEvent[] }
  | { t: 'missed' }
  | { t: 'chatAll'; msgs: ChatMsg[] }
  | { t: 'chat'; msg: ChatMsg; cid?: string }
  | { t: 'mention'; id: number; from: number }
  | { t: 'voiceData'; id: number; data: string }  // a voice message's clip (base64), to the phone that asked; else err ref 'voice:<id>'
  | { t: 'buzz'; from: string }            // to the host: a player buzzed
  | { t: 'ping' }                          // the host pinged everyone
  | { t: 'err'; error: string; ref?: string }
  | { t: 'bye'; why: 'kicked' | 'closed' | 'left' };

/** What the hub (one per account, while the app is open) pushes. */
export type HubOut =
  | { t: 'presence'; uid: string; on: boolean; st: '' | 'lobby' | 'game'; op: boolean; n: number }
  | { t: 'note'; note: Notification }
  | { t: 'unread'; n: number };

export interface Notification {
  id: string; kind: 'invite' | 'join_request' | 'let_in' | 'friend_request' | 'friend_accept' | 'wifi_confirm' | 'wifi_result' | 'title_lost';
  from: import('./index.ts').UserCard; code: string | null; at: number; expiresAt: number; read: boolean;
  wifi?: WifiNote;  // wifi_confirm (asked to confirm a Wi-Fi game) and wifi_result (my request was decided); id = 'w:' + request id
  title?: 'best' | 'mafia' | 'det' | 'doc' | 'first';
  result?: 'joined' | 'let_in' | 'accepted' | 'declined' | 'dismissed' | 'expired' | null;  // handled (kept 24 h, read-only)  // title_lost: `from` took this Everyone-leaderboard title from me; id = 'b:' + note id
}
/** A request to add a Wi-Fi game to online history, as the bell and History show it. */
export interface WifiNote {
  request: string; status: WifiStatus; reason: string | null; players: number; winner: 'mafia' | 'citizens' | 'jester' | null; playedAt: number;
  winner2?: string | null;  // 1.4.0: the real result (winner: one a 1.3 app knows)
  seat: number | null; role: Role | null;  // mine in that game (1.3.0: a role a 1.2 app knows; role2 the real one)
  role2?: Role | null;
}
export type WifiStatus = 'pending' | 'approved' | 'declined' | 'expired' | 'rejected';

/** Push notifications: this device's FCM token and the language its texts should use. */
export const PushTokenIn = z.object({ token: z.string().min(20).max(4096), lang: z.enum(['en', 'ar']) }).strict();
/** The host asks to add a finished Wi-Fi game to online history. Every seat must be a signed-in player. */
export const WifiRequestIn = z.object({
  key: z.string().min(1).max(64),                   // the game's id on the phones ("<room>-<ended at>")
  record: z.record(z.string(), z.unknown()),        // the engine's game record, replayed by the server
  seats: z.array(z.object({ seat: z.number().int().min(0).max(19), userId: z.string().min(1).max(64), name: z.string().min(1).max(18) }).strict()).min(4).max(20),
  app: z.string().max(32).optional(),
}).strict();
export const WifiAnswer = z.object({ yes: z.boolean() }).strict();
/** A Wi-Fi request in History → Wi-Fi: mine as host (any status), or an approved game I played in. */
export interface WifiGameInfo {
  id: string; key: string; status: WifiStatus; reason: string | null; playedAt: number; players: number; winner: 'mafia' | 'citizens' | 'jester' | null; winner2?: string | null;
  host: boolean; waiting: number; total: number; gameId: string | null; seat: number | null; role: Role | null; role2?: Role | null; record: unknown | null;
}

export const Invite = z.object({ userId: z.string().max(64), code: z.string().regex(/^\d{6}$/) }).strict();
export const JoinRequest = z.object({ userId: z.string().max(64) }).strict();
export const Handled = z.object({ result: z.enum(['joined', 'let_in', 'accepted', 'declined', 'dismissed']) }).strict();
export const MarkRead = z.object({ ids: z.array(z.string().max(64)).max(100).optional() }).strict();
export const MarkGame = z.object({ valid: z.boolean() }).strict();

export type { Role };
