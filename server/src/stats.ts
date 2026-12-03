// Stats (S8-1, S8-2): the old app's titles, leaderboard and player profile, with the same rules, over three sources:
// online games, Wi-Fi games approved into online history, and games imported from the old app. Valid games only.
// "Mine" = the games I played in (and the old games I imported); "Everyone" = all accounts, server-vouched games only
// (online + approved Wi-Fi), 10-game minimum, opted-in accounts.
import { Hono } from 'hono';
import { nameKey, type Role } from '@mafia/engine';
import type { Notification } from '@mafia/protocol';
import { pushTo } from './hub.ts';
import { sendPush } from './push.ts';
import { ApiErr, avatarOf, card, DAY, type AppEnv, type Deps, type Env, type UserRow } from './lib.ts';
import { addGame, blank, built, loadTotals, rebuildTotals, ROLES, syncGame, won, type Tot } from './totals.ts';
import { ratingTitles } from './ratings.ts';

export interface SSeat { key: string; userId: string | null; name: string; role: Role; alive: boolean }
export interface SGame {
  id: string; source: 'online' | 'wifi' | 'old'; playedAt: number; winner: 'mafia' | 'citizens' | 'jester' | 'killer' | 'lovers' | 'draw'; days: number; seats: SSeat[];
  ev: { first: number | null; kills: number[]; outs: number[]; saves: number[]; caught: number[]; guards?: number[]; lovers?: [number, number] };  // caught: detective seats; guards: Bodyguard seats (1.1.0); lovers: 1.4.0
}
/** q: ranked (5+ games); prov: "Provisional" (5-9); r: the adjusted win rate the board ranks (1.4.x phones show it as the
 *  win rate, R10); raw: wins ÷ games; ma: the adjusted Mafia win rate ("Best Mafia"). */
export interface PlayerStat { key: string; userId: string | null; name: string; g: number; w: number; mg: number; mw: number; tg: number; tw: number; sv: number; ct: number; fk: number; q: boolean; r: number; prov: boolean; raw: number; ma: number }
export type TitleKey = 'best' | 'mafia' | 'det' | 'doc' | 'first';

export const userKey = (id: string) => 'u:' + id;
export const nameKeyOf = (n: string) => 'n:' + nameKey(n);

/** 1.5.0 (his rulings T1-T5, Sprint 22): the board ranks an adjusted win rate, (wins + K × average) ÷ (games + K), with
 *  K = 20 overall and 10 for one role. The averages come from the same games; a role with under 30 games uses its
 *  side's (town, Mafia, the neutrals), a side with under 30 the overall one. 5 games to be ranked, "Provisional" under 10. */
export const K_ALL = 20, K_ROLE = 10, MIN_RANK = 5, MIN_FULL = 10, MIN_ROLE = 5, MIN_AVG = 30;
const TOWN = ROLES.filter(r => r !== 'mafia' && r !== 'jester' && r !== 'killer');
export const adjusted = (w: number, g: number, avg: number, k: number) => (w + k * avg) / (g + k);
export function averages(star: Tot) {
  const all = star.g ? star.w / star.g : 0.5;
  const side = (rs: Role[]) => { const g = rs.reduce((x, r) => x + star.roles[r][0], 0), w = rs.reduce((x, r) => x + star.roles[r][1], 0); return g >= MIN_AVG ? w / g : all; };
  const sideOf = (r: Role): Role[] => (r === 'mafia' ? ['mafia'] : r === 'jester' || r === 'killer' ? ['jester', 'killer'] : TOWN);
  return { all, role: (r: Role) => (star.roles[r][0] >= MIN_AVG ? star.roles[r][1] / star.roles[r][0] : side(sideOf(r))) };
}
type Avg = ReturnType<typeof averages>;

function statOf(t: Tot, avg: Avg): PlayerStat {
  const [mg, mw] = t.roles.mafia, tg = TOWN.reduce((x, r) => x + t.roles[r][0], 0), tw = TOWN.reduce((x, r) => x + t.roles[r][1], 0);
  return { key: t.k, userId: t.uid, name: t.name, g: t.g, w: t.w, mg, mw, tg, tw, sv: t.sv, ct: t.ct, fk: t.fk,
    q: t.g >= MIN_RANK, prov: t.g >= MIN_RANK && t.g < MIN_FULL, raw: t.g ? t.w / t.g : 0, r: adjusted(t.w, t.g, avg.all, K_ALL), ma: adjusted(mw, mg, avg.role('mafia'), K_ROLE) };
}

/** The board and the titles from totals: the ranked (10+ games) first, then the Provisional, then the rest, each by
 *  the adjusted rate, then wins, then games. A tie leaves a title with whoever holds it ([1.2.1 hotfix]). */
export function rank(players: Map<string, Tot>, star: Tot, keep: (p: PlayerStat) => boolean = () => true, holders: Partial<Record<TitleKey, string | null>> = {}) {
  const avg = averages(star);
  const all = [...players.values()].filter(t => t.k !== '*' && t.g > 0).map(t => statOf(t, avg)).filter(keep);
  const tier = (p: PlayerStat) => (p.g >= MIN_FULL ? 0 : p.q ? 1 : 2);
  const order = (a: PlayerStat, b: PlayerStat) => tier(a) - tier(b) || (b.r - a.r) || (b.w - a.w) || (b.g - a.g);
  const ranked = all.slice().sort(order);
  const pick = (k: TitleKey, list: PlayerStat[], cmp: (a: PlayerStat, b: PlayerStat) => number) => {
    const t = list.slice().sort(cmp)[0] ?? null, h = holders[k] ? list.find(p => p.userId === holders[k]) : undefined;
    return t && h && cmp(h, t) === 0 ? h : t;
  };
  const by = (f: (p: PlayerStat) => number) => (a: PlayerStat, b: PlayerStat) => f(b) - f(a);
  const top = (k: TitleKey, f: (p: PlayerStat) => number) => pick(k, all.filter(p => f(p) > 0), by(f));
  const titles: Record<TitleKey, PlayerStat | null> = {
    best: pick('best', ranked.filter(p => p.q), order),
    mafia: pick('mafia', all.filter(p => p.mg >= MIN_ROLE && p.mw > 0), (a, b) => (b.ma - a.ma) || (b.mw - a.mw)),  // [Quin Q9] a win, at least
    det: top('det', p => p.ct), doc: top('doc', p => p.sv), first: top('first', p => p.fk),
  };
  return { ranked, titles, avg };
}

/** The same board from games in memory (the totals must hold the same numbers: the tests compare them). */
export function board(games: SGame[], keep: (p: PlayerStat) => boolean = () => true, holders: Partial<Record<TitleKey, string | null>> = {}) {
  const m = new Map<string, Tot>();
  for (const g of games) addGame(m, g);
  return rank(m, m.get('*') ?? blank('*', null, ''), keep, holders);
}

/** The old app's profileView(), plus the best partner (the Mafia teammate you win with most). */
export function profile(games: SGame[], key: string, avg: Avg = averages(blank('*', null, ''))) {
  const mine = games.filter(g => g.seats.some(s => s.key === key)).sort((a, b) => b.playedAt - a.playedAt);
  const R: Record<Role, [number, number]> = { mafia: [0, 0], doctor: [0, 0], detective: [0, 0], citizen: [0, 0], sniper: [0, 0], jester: [0, 0], bodyguard: [0, 0],
    hunter: [0, 0], mayor: [0, 0], watcher: [0, 0], killer: [0, 0], cupid: [0, 0] };  // 1.3.0; 1.4.0
  const by = new Map<string, { name: string; userId: string | null; n: number }>(), mates = new Map<string, { name: string; userId: string | null; n: number }>();
  let w = 0, sv = 0, ct = 0, kd = 0, vo = 0, gd = 0;
  const form: boolean[] = [];
  const bump = (m: typeof by, s: SSeat) => { const x = m.get(s.key) ?? { name: s.name, userId: s.userId, n: 0 }; x.n++; m.set(s.key, x); };
  for (const g of mine) {
    const i = g.seats.findIndex(s => s.key === key), r = g.seats[i].role, x = won(g, i);
    R[r][0]++; if (x) { R[r][1]++; w++; }
    if (form.length < 8) form.push(x);
    sv += g.ev.saves.filter(q => q === i).length;
    ct += g.ev.caught.filter(q => q === i).length;
    vo += g.ev.outs.filter(q => q === i).length;
    gd += (g.ev.guards ?? []).filter(q => q === i).length;
    for (const q of g.ev.kills) if (q === i) { kd++; g.seats.forEach((s, j) => { if (s.role === 'mafia' && j !== i) bump(by, s); }); }
    if (r === 'mafia' && x) g.seats.forEach((s, j) => { if (s.role === 'mafia' && j !== i) bump(mates, s); });
  }
  // 1.5.0 (A2): the best role is the best adjusted rate with 5+ games in it; with none, the most played (as before)
  const score = (r: Role) => adjusted(R[r][1], R[r][0], avg.role(r), K_ROLE);
  const pick = (roles: Role[]) => roles.filter(r => R[r][0] >= MIN_ROLE).sort((a, b) => (score(b) - score(a)) || (R[b][0] - R[a][0]))[0]
    ?? roles.slice().sort((a, b) => R[b][0] - R[a][0])[0];
  // [Quin Q1] `best` stays one of the four roles a 0.4 app knows (it reads it as a role name); 1.0.0 reads `best1`
  const best = pick(['mafia', 'doctor', 'detective', 'citizen']), best1 = pick(Object.keys(R) as Role[]);
  const side = (['doctor', 'detective', 'citizen', 'sniper', 'bodyguard', 'hunter', 'mayor', 'watcher', 'cupid'] as const).reduce((a, r) => [a[0] + R[r][0], a[1] + R[r][1]], [0, 0]);
  const most = (m: typeof by) => [...m.values()].sort((a, b) => b.n - a.n)[0] ?? null;
  const seat = mine[0]?.seats.find(s => s.key === key);
  return {
    key, name: seat?.name ?? '', userId: seat?.userId ?? null, games: mine.length, wins: w, best, best1, roles: R,
    bestOk: R[best1][0] >= MIN_ROLE,  // 1.5.0: the best role counts only with 5 games in it ("2 more games" otherwise)
    mafia: R.mafia, side, nemesis: most(by), partner: most(mates), moments: { saves: sv, caught: ct, killed: kd, out: vo, guards: gd }, form,
  };
}

// ---------------------------------------------------------------- loading the games
interface GRow { id: string; source: string; played_at: number; winner: 'mafia' | 'citizens' | 'jester'; days: number; stats: string }
interface PRow { game_id: string; seat: number; user_id: string | null; name: string; role: Role; alive: number }

/** Online / Wi-Fi games from `games`: all of them (Everyone) or the ones `uid` played in. Valid only. */
async function onlineGames(db: D1Database, uid: string | null, since: number): Promise<SGame[]> {
  const where = `g.valid = 1 AND g.played_at >= ?1${uid ? ' AND g.id IN (SELECT game_id FROM game_players WHERE user_id = ?2)' : ''}`;
  // ponytail: Everyone reads every valid game on each request; materialize per-player totals when games reach the thousands
  const [{ results: gs }, { results: ps }] = await Promise.all([
    db.prepare(`SELECT g.id, g.source, g.played_at, g.winner, g.days, g.stats FROM games g WHERE ${where}`).bind(...(uid ? [since, uid] : [since])).all<GRow>(),
    db.prepare(`SELECT p.game_id, p.seat, p.user_id, p.name, p.role, p.alive FROM game_players p JOIN games g ON g.id = p.game_id WHERE ${where} ORDER BY p.seat`)
      .bind(...(uid ? [since, uid] : [since])).all<PRow>(),
  ]);
  const seats = new Map<string, PRow[]>();
  for (const p of ps) (seats.get(p.game_id) ?? seats.set(p.game_id, []).get(p.game_id)!).push(p);
  return gs.map(g => toSGame(g, seats.get(g.id) ?? []));
}
function toSGame(g: GRow, ps: PRow[]): SGame {
  {
    const st = JSON.parse(g.stats) as { first: number | null; kills: number[]; outs: number[]; saves: number[]; caught: [number, number][]; guards?: [number, number][]; lovers?: [number, number] };
    return { id: g.id, source: g.source === 'wifi' ? 'wifi' : 'online', playedAt: g.played_at, winner: g.winner, days: g.days,
      seats: ps.map(p => ({ key: p.user_id ? userKey(p.user_id) : nameKeyOf(p.name), userId: p.user_id, name: p.name, role: p.role, alive: !!p.alive })),
      ev: { first: st.first, kills: st.kills ?? [], outs: st.outs ?? [], saves: st.saves ?? [], caught: (st.caught ?? []).map(c => c[0]), guards: (st.guards ?? []).map(c => c[0]), ...(st.lovers ? { lovers: st.lovers } : {}) } };
  }
}

/** One online or Wi-Fi game by id, and whether it counts (valid), for the totals. */
async function loadGame(db: D1Database, id: string): Promise<{ g: SGame; counts: boolean } | null> {
  const g = await db.prepare('SELECT id, source, played_at, winner, days, stats, valid FROM games WHERE id = ?').bind(id).first<GRow & { valid: number }>();
  if (!g) return null;
  const { results: ps } = await db.prepare('SELECT game_id, seat, user_id, name, role, alive FROM game_players WHERE game_id = ? ORDER BY seat').bind(id).all<PRow>();
  return { g: toSGame(g, ps), counts: g.valid === 1 };
}

/** A game written into D1 without the room or Wi-Fi code (the tests): count it as they do (the first time, build all). */
export async function countGame(env: Env, id: string, now: number) {
  if (!(await built(env.DB))) await rebuildTotals(env, await boardGames(env, 'all', 0, now), now);
  else await syncGame(env, id, x => loadGame(env.DB, x));
}

/** The old players list (settings.old_players): {names: {real name: @handle / account id / null}, tests: [test names]}. */
export async function oldPlayers(db: D1Database) {
  const row = await db.prepare("SELECT value FROM settings WHERE key = 'old_players'").first<{ value: string }>();
  const v = row ? JSON.parse(row.value) as { names?: Record<string, string | null>; tests?: string[] } : {};
  return { names: v.names ?? {}, tests: v.tests ?? [] };
}

/** Old names → accounts: the names claimed in the app ("Which one were you?"), then the settings list (handle or id).
 *  real / tests: the name keys marked as real players / test names (S12-1: a game counts when every name is real). */
export async function oldNameOwners(db: D1Database) {
  const own = new Map<string, string>();
  const { names, tests } = await oldPlayers(db);
  const wanted = Object.entries(names).filter(([, v]) => !!v) as [string, string][];
  if (wanted.length) {
    const { results } = await db.prepare(`SELECT id, handle FROM users WHERE id IN (${wanted.map(() => '?').join(',')}) OR handle IN (${wanted.map(() => '?').join(',')})`)
      .bind(...wanted.map(([, v]) => v), ...wanted.map(([, v]) => v.replace(/^@/, ''))).all<{ id: string; handle: string | null }>();
    for (const [n, v] of wanted) { const u = results.find(x => x.id === v || (x.handle && x.handle.toLowerCase() === v.replace(/^@/, '').toLowerCase())); if (u) own.set(nameKey(n), u.id); }
  }
  const { results: claims } = await db.prepare('SELECT name_key, user_id FROM legacy_claims').all<{ name_key: string; user_id: string }>();
  for (const c of claims) own.set(c.name_key, c.user_id);
  return { own, list: Object.keys(names), real: new Set(Object.keys(names).map(nameKey)), tests: new Set(tests.map(nameKey)) };
}

/** [S12-1] An old game counts once every name in it is marked a real player; a test name keeps it out for good. */
export const oldStatus = (names: string[], real: Set<string>, tests: Set<string>): 'counted' | 'test' | 'waiting' =>
  names.some(n => tests.has(nameKey(n))) ? 'test' : names.every(n => real.has(nameKey(n))) ? 'counted' : 'waiting';

/** [S13-1] Every old game that counts (valid, every name marked a real player), whoever imported it. */
async function oldGames(db: D1Database, since: number): Promise<SGame[]> {
  const { own, real, tests } = await oldNameOwners(db);
  const { results: gs } = await db.prepare('SELECT id, raw, played_at FROM legacy_games WHERE valid = 1 AND played_at >= ?')
    .bind(since).all<{ id: string; raw: string; played_at: number }>();
  return gs.map(g => ({ g, o: JSON.parse(g.raw) })).filter(x => oldStatus(x.o.names, real, tests) === 'counted')
    .map(({ g, o }) => fromOld(g.id, o, g.played_at, own));
}

/** An old app LogEntry as a stats game (its seats owned by an account when the name is someone's). */
export function fromOld(id: string, o: { names: string[]; roles: Role[]; alive: boolean[]; winner: 'mafia' | 'citizens'; days: number; ev?: { first?: number | null; saves?: number[]; caught?: string[]; kills?: number[]; outs?: number[] } }, playedAt: number, own: Map<string, string>): SGame {
  const ev = o.ev ?? {};
  return { id, source: 'old', playedAt, winner: o.winner, days: o.days,
    seats: o.names.map((name, i) => { const u = own.get(nameKey(name)) ?? null; return { key: u ? userKey(u) : nameKeyOf(name), userId: u, name, role: o.roles[i], alive: !!o.alive[i] }; }),
    ev: { first: ev.first ?? null, kills: ev.kills ?? [], outs: ev.outs ?? [], saves: ev.saves ?? [], caught: (ev.caught ?? []).map(x => +String(x).split(':')[0]) } };
}

/** [S13-1] One board, the same on every phone (his note: "the leaderboard should be unified, from the database"):
 *  the old app's rule of 3 valid games to be ranked; the top 100 rows (and always mine). */
export const BOARD_MIN = MIN_RANK, BOARD_TOP = 100;
const SRCS = (source: string) => (source === 'all' ? ['online', 'wifi', 'old'] : source === 'online' ? ['online', 'old'] : [source]);

/** The games the board is built from: online, approved Wi-Fi and counted old games, for everyone. */
export async function boardGames(env: Env, source: string, days: number, now: number) {
  const since = days > 0 ? now - days * DAY : 0;
  const games = [...await onlineGames(env.DB, null, since), ...(source === 'wifi' ? [] : await oldGames(env.DB, since))];
  // [1.2.1 hotfix] his note: every old player is linked, so the old app's games are part of Online ('old' alone: 1.2.0 phones)
  return source === 'all' ? games : games.filter(g => source === 'online' ? g.source !== 'wifi' : g.source === source);
}

/** On the board: an old player without an account (by name), or an account that shows itself and isn't banned. */
const shownOnBoard = (users: Map<string, UserRow>, id: string | null) => {
  if (!id) return true;
  const u = users.get(id) as (UserRow & { on_board: number }) | undefined;
  return !!u && !u.banned_at && u.on_board === 1;
};

/** Account cards for the board's accounts (Everyone: only those who show themselves, never banned). */
async function people(db: D1Database, ids: string[]) {
  if (!ids.length) return new Map<string, UserRow>();
  const { results } = await db.prepare(`SELECT * FROM users WHERE id IN (${ids.map(() => '?').join(',')})`).bind(...ids).all<UserRow & { on_board: number }>();
  return new Map(results.map(u => [u.id, u]));
}

export const statsRoutes = new Hono<AppEnv>();
const Q = (c: { req: { query(k: string): string | undefined } }) => {
  const source = ['online', 'wifi', 'old'].includes(c.req.query('source') ?? '') ? c.req.query('source')! : 'all';
  return { source, days: c.req.query('days') === '30' ? 30 : 0 };
};

/** GET /v1/stats?source=all|online|wifi|old&days=0|30: the one board (S13-1). */
statsRoutes.get('/', async c => {
  const { source, days } = Q(c), me = c.var.user, now = c.var.deps.now();
  if (!(await built(c.env.DB))) await refreshTitles(c.env, c.var.deps, true);  // E-D6: the first 1.5.0 read builds the totals, quietly
  const { players, star } = await loadTotals(c.env.DB, SRCS(source), days, now);
  const users = await people(c.env.DB, [...new Set([...players.values()].map(t => t.uid).filter((x): x is string => !!x))]);
  // accounts that hide themselves or are banned stay off the board (titles go to the best of the rest)
  const { ranked, titles } = rank(players, star, p => shownOnBoard(users, p.userId), await holders(c.env.DB));
  const out = (p: PlayerStat, rank: number | null) => {
    const u = p.userId ? users.get(p.userId) : undefined;
    return { ...p, rank, name: u?.display ?? p.name, handle: u?.handle ?? null, avatar: u ? avatarOf(u) : null, me: p.userId === me.id };
  };
  // equal records share a rank (1, 1, 1, 4), [QA] S8 #5: identical players were numbered in an arbitrary order
  let pos = 0, rk = 0, prev: PlayerStat | null = null;
  const rows = ranked.map(p => {
    if (!p.q) return out(p, null);
    pos++;
    if (!prev || prev.r !== p.r || prev.w !== p.w || prev.g !== p.g || prev.prov !== p.prov) rk = pos;
    prev = p;
    return out(p, rk);
  });
  const mine = rows.find(r => r.me) ?? null;
  return c.json({
    board: rows.slice(0, BOARD_TOP), me: mine, minGames: MIN_RANK, fullGames: MIN_FULL, games: star.n,
    titles: Object.fromEntries((Object.keys(titles) as TitleKey[]).map(k => [k, titles[k] ? out(titles[k]!, null) : null])),
  });
});

/** GET /v1/stats/player?key=u:<id>|n:<name>&source&days: a player's profile within the board's games. */
statsRoutes.get('/player', async c => {
  const { source, days } = Q(c), key = c.req.query('key') ?? '';
  if (!/^(u|n):.{1,64}$/.test(key)) throw new ApiErr(400, 'bad_request');
  const now = c.var.deps.now(), since = days > 0 ? now - days * DAY : 0;
  // only this player's games (an account's online games by id; the old app's are few), and the averages from the totals
  const games = key.startsWith('u:')
    ? [...await onlineGames(c.env.DB, key.slice(2), since), ...(source === 'wifi' ? [] : await oldGames(c.env.DB, since))].filter(g => source === 'all' || (source === 'online' ? g.source !== 'wifi' : g.source === source))
    : await boardGames(c.env, source, days, now);
  const { star } = await loadTotals(c.env.DB, SRCS(source), days, now, true);
  const p = profile(games, key, averages(star));
  if (!p.games) throw new ApiErr(404, 'not_found');
  const ids = [p.userId, p.nemesis?.userId, p.partner?.userId].filter((x): x is string => !!x);
  const users = await people(c.env.DB, ids);
  const named = (x: { name: string; userId: string | null; n: number } | null) => x && { ...x, name: (x.userId && users.get(x.userId)?.display) || x.name };
  const u = p.userId ? users.get(p.userId) : undefined;
  return c.json({ ...p, minGames: MIN_RANK, name: u?.display ?? p.name, card: u ? card(u, 'none') : null, nemesis: named(p.nemesis), partner: named(p.partner) });
});

// ---------------------------------------------------------------- P4: a title taken from you (the board)
const TITLE_NAMES: Record<TitleKey, string> = { best: 'Best player', mafia: 'Best Mafia', det: 'Best Detective', doc: 'Best Doctor', first: 'Most killed first' };
export const TITLE_NOTE_TTL = 30 * DAY;  // N8

/** Who holds each Everyone title now (settings.titles, account ids). */
async function holders(db: D1Database) {
  const row = await db.prepare("SELECT value FROM settings WHERE key = 'titles'").first<{ value: string }>();
  return (row ? JSON.parse(row.value) : {}) as Partial<Record<TitleKey, string | null>>;
}

/** After a game counts (or stops counting): works out the Everyone titles and tells anyone who lost one.
 *  quiet: the admin's own bookkeeping (Old players) moves titles without notes (Quin Q3: a misclick or a double tap pushed players). */
export async function refreshTitles(env: Env, deps: Pick<Deps, 'push' | 'now'>, quiet = false, change?: { game: string } | 'rebuild') {
  try {
    // 1.5.0 (D2): the totals change first: one game, or everything (old players, the nightly safety net, the first
    // 1.5.0 build, which moves the titles quietly, once: T9)
    const first = !(await built(env.DB));
    if (first || change === 'rebuild') await rebuildTotals(env, await boardGames(env, 'all', 0, deps.now()), deps.now());
    else if (change) await syncGame(env, change.game, id => loadGame(env.DB, id));
    quiet ||= first;
    const { players, star } = await loadTotals(env.DB, SRCS('all'), 0, deps.now());
    const users = await people(env.DB, [...new Set([...players.values()].map(t => t.uid).filter((x): x is string => !!x))]);
    const before = await holders(env.DB);
    const { titles } = rank(players, star, p => shownOnBoard(users, p.userId), before);
    const now = Object.fromEntries((Object.keys(titles) as TitleKey[]).map(k => [k, titles[k]?.userId ?? null])) as Record<TitleKey, string | null>;
    // [S24, his Q22] the titles follow the points rating ("Killed first" stays the totals'); the first time, quietly (T9)
    Object.assign(now, await ratingTitles(env.DB, before));
    if (!(await env.DB.prepare("SELECT 1 FROM settings WHERE key = 'titles_rating'").first())) {
      quiet = true;
      await env.DB.prepare("INSERT INTO settings (key, value, updated_at) VALUES ('titles_rating', '1', ?) ON CONFLICT (key) DO NOTHING").bind(deps.now()).run();
    }
    await env.DB.prepare("INSERT INTO settings (key, value, updated_at) VALUES ('titles', ?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at")
      .bind(JSON.stringify(now), deps.now()).run();
    for (const k of quiet ? [] : Object.keys(now) as TitleKey[]) {
      const lost = before[k], won = now[k];
      if (!lost || !won || lost === won) continue;
      const by = (await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(won).first<UserRow>())!;
      const id = crypto.randomUUID(), at = deps.now();
      await env.DB.prepare('INSERT INTO bell_notes (id, user_id, kind, data, created_at, expires_at) VALUES (?, ?, ?, ?, ?, ?)')
        .bind(id, lost, 'title_lost', JSON.stringify({ title: k, by: won }), at, at + TITLE_NOTE_TTL).run();
      const note: Notification = { id: 'b:' + id, kind: 'title_lost', from: card(by, 'none'), code: null, at, expiresAt: at + TITLE_NOTE_TTL, read: false, title: k };
      if (!(await pushTo(env, lost, { t: 'note', note })))
        await sendPush(env, deps as Deps, lost, 'title_lost', { name: by.display, code: TITLE_NAMES[k], tag: 'title:' + k, data: { id: note.id, title: k } });
    }
  } catch (e) { console.error('titles', e); }  // a title note never fails the game that caused it
}

/** The bell's other notes (titles taken), for the bell list. */
export async function bellNotes(db: D1Database, uid: string, now: number): Promise<Notification[]> {
  const { results } = await db.prepare('SELECT * FROM bell_notes WHERE user_id = ? AND expires_at > ? ORDER BY created_at DESC LIMIT 20').bind(uid, now)
    .all<{ id: string; kind: string; data: string; created_at: number; expires_at: number; read_at: number | null }>();
  const data = results.map(r => ({ r, d: JSON.parse(r.data) as { title: TitleKey; by: string } }));
  const users = await people(db, [...new Set(data.map(x => x.d.by))]);
  const gone: UserRow = { id: '', handle: null, display: '?', avatar_preset: 0, avatar_ver: 0, fav_role: '', show_online: 0, created_at: 0 };
  return data.map(({ r, d }) => ({ id: 'b:' + r.id, kind: 'title_lost' as const, from: card(users.get(d.by) ?? gone, 'none'), code: null, at: r.created_at, expiresAt: r.expires_at, read: r.read_at != null, title: d.title }));
}
export async function readBell(db: D1Database, uid: string, ids: string[] | undefined, now: number) {
  const b = ids?.filter(i => i.startsWith('b:')).map(i => i.slice(2));
  if (b && !b.length) return;
  await db.prepare(`UPDATE bell_notes SET read_at = ? WHERE user_id = ? AND read_at IS NULL${b ? ` AND id IN (${b.map(() => '?').join(',')})` : ''}`).bind(now, uid, ...(b ?? [])).run();
}
export async function dismissBell(db: D1Database, uid: string, id: string | null) {
  await db.prepare(`DELETE FROM bell_notes WHERE user_id = ?${id ? ' AND id = ?' : ''}`).bind(...(id ? [uid, id] : [uid])).run();
}
