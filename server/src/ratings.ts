// Sprint 24 (1.7.0, docs/sprint-24-prd.md): the points rating, server side. Only online games are rated (his §7.1).
// The values live in @mafia/engine's rating.ts; this file applies them to accounts and serves the boards.
// - A game is rated when the room saves it (rateGame): one D1 batch of ~10 statements (multi-row, ≤100 bound values each).
// - The recalculation (his §11) is rateAll(): pure, in order, from the records; scripts/ratings.ts runs it as a dry
//   run against production (read-only) and writes the SQL to apply, so nothing here rebuilds on its own.
import { Hono } from 'hono';
import { mvp, perf, RATING, ratingChange, rateRole, replay, seasonOf, tierOf, total, winners, type GameRecord, type GameState, type RateResult } from '@mafia/engine';
import { ApiErr, type AppEnv } from './lib.ts';

/** One online game, as the room ends it or a replay of its record gives it. left: seats that left it (his §7.2). */
export interface RatedGame { id: string; playedAt: number; s: GameState; uids: (string | null)[]; left: Set<number> }
export interface ChangeRow {
  game_id: string; uid: string; seat: number; mode: string; season: string; role: string; result: RateResult;
  base: number; size: number; place: number; mvp: number; change: number; perf: number; played_at: number;
}

/** Each account's change for one game; `played(uid)` = its rated games so far (placement, his §7.3). Pure. */
export function changesFor(g: RatedGame, played: (uid: string) => number): ChangeRow[] {
  const s = g.s, n = s.names.length;
  if (!s.winner || n < RATING.minPlayers) return [];  // completed, 4+ players (§7.1)
  // [Quin Q5] a player who left is never the MVP (his §7.2): the MVP and the performance points see him as removed
  const out = [...new Set([...(s.stats.removed ?? []), ...g.left])];
  const game = { winner: s.winner, roles: s.roles, alive: s.alive, stats: { ...s.stats, removed: out }, sheikh: s.sheikh };
  const won = winners(s.winner, s.roles, s.stats.lovers), pts = perf(game).map(total), best = mvp(game)?.seat;
  const mode = s.mode ?? 'classic', season = seasonOf(g.playedAt);
  return g.uids.flatMap((uid, i): ChangeRow[] => {
    if (!uid) return [];
    const left = g.left.has(i) || !!s.stats.removed?.includes(i);
    const result: RateResult = left ? 'left' : s.winner === 'draw' ? 'draw' : won.has(i) ? 'win' : 'loss';
    const role = rateRole(s.roles[i], i, { sheikh: s.sheikh, framer: s.framer, silencer: s.silencer });
    const c = ratingChange(role, result, n, played(uid) < RATING.placementGames, best === i && !left);
    return [{ game_id: g.id, uid, seat: i, mode, season, role, result, base: c.base, size: c.size, place: c.place, mvp: c.mvp, change: c.change,
      perf: left ? 0 : pts[i], played_at: g.playedAt }];
  });
}

const COLS = ['game_id', 'uid', 'seat', 'mode', 'season', 'role', 'result', 'base', 'size', 'place', 'mvp', 'change', 'perf', 'played_at'] as const;
/** Multi-row INSERTs, at most 100 bound values each (D1's limit). */
function inserts(db: D1Database, sql: (rows: string) => string, width: number, rows: unknown[][]) {
  const per = Math.floor(100 / width), out: D1PreparedStatement[] = [];
  for (let i = 0; i < rows.length; i += per) {
    const chunk = rows.slice(i, i + per);
    out.push(db.prepare(sql(chunk.map(() => `(${Array(width).fill('?').join(', ')})`).join(', '))).bind(...chunk.flat()));
  }
  return out;
}
/** The statements that add (sign 1) or take back (sign −1) these changes: the four ratings each (mode and all modes,
 *  season and all time) and the per-role numbers; adding also writes the audit rows, taking back deletes them. */
function writes(db: D1Database, rows: ChangeRow[], sign: 1 | -1) {
  const won = (r: ChangeRow) => (r.result === 'win' ? sign : 0), uids = [...new Set(rows.map(r => r.uid))];
  const keys = rows.flatMap(r => [[r.uid, r.mode, r.season], [r.uid, '*', r.season], [r.uid, r.mode, 'all'], [r.uid, '*', 'all']]
    .map(k => [...k, RATING.start + sign * r.change, sign, won(r)]));
  return [
    ...(sign > 0 ? inserts(db, v => `INSERT INTO rating_changes (${COLS.join(', ')}) VALUES ${v}`, COLS.length, rows.map(r => COLS.map(c => r[c])))
      : rows.length ? [db.prepare('DELETE FROM rating_changes WHERE game_id = ?').bind(rows[0].game_id)] : []),
    ...inserts(db, v => `INSERT INTO ratings (uid, mode, season, rating, games, wins) VALUES ${v}
      ON CONFLICT (uid, mode, season) DO UPDATE SET rating = rating + excluded.rating - ${RATING.start}, games = games + excluded.games, wins = wins + excluded.wins`, 6, keys),
    // All time = the best season only (never a sum): the highest season rating the account has held, per mode and over all
    // modes. The 'all' row's games and wins above stay running totals (placement and the board's minimum read them).
    ...uids.length ? [db.prepare(`UPDATE ratings SET rating = COALESCE((SELECT MAX(x.rating) FROM ratings x
      WHERE x.uid = ratings.uid AND x.mode = ratings.mode AND x.season != 'all'), rating) WHERE season = 'all' AND uid IN (${
      uids.map(() => '?').join(',')})`).bind(...uids)] : [],
    ...inserts(db, v => `INSERT INTO role_stats (uid, role, games, wins, perf) VALUES ${v}
      ON CONFLICT (uid, role) DO UPDATE SET games = games + excluded.games, wins = wins + excluded.wins, perf = perf + excluded.perf`, 5,
      rows.map(r => [r.uid, r.role, sign, won(r), sign * r.perf])),
  ];
}
const leftJson = (g: RatedGame) => JSON.stringify([...g.left].sort((a, b) => a - b));

/** Rates one online game, once (a second call does nothing). Returns the changes it applied. */
export async function rateGame(db: D1Database, g: RatedGame, now: number): Promise<ChangeRow[]> {
  const uids = [...new Set(g.uids.filter((u): u is string => !!u))];
  if (!uids.length) return [];
  const { results } = await db.prepare(`SELECT uid, games FROM ratings WHERE mode = '*' AND season = 'all' AND uid IN (${uids.map(() => '?').join(',')})`)
    .bind(...uids).all<{ uid: string; games: number }>();
  const played = new Map(results.map(r => [r.uid, r.games])), rows = changesFor(g, u => played.get(u) ?? 0);
  if (!rows.length) return [];
  // the rated row first: a game rated before fails the whole batch (atomic), so it is applied once
  try { await db.batch([db.prepare('INSERT INTO rated (game_id, at, left) VALUES (?, ?, ?)').bind(g.id, now, leftJson(g)), ...writes(db, rows, 1)]); } catch (e) {
    if (await db.prepare('SELECT 1 FROM rated WHERE game_id = ?').bind(g.id).first()) return [];  // rated already
    throw e;
  }
  return rows;
}

/** [Quin Q2] A game marked "doesn't count" (or counting again): its changes are taken back, or put back, once. Its later
 *  games keep the placement they were rated with (a rebuild redoes those exactly). Online games only. */
export async function syncRating(db: D1Database, gameId: string, now: number) {
  const g = await db.prepare(`SELECT valid, source, record, played_at FROM games WHERE id = ?`).bind(gameId).first<{ valid: number; source: string; record: string | null; played_at: number }>();
  if (!g || g.source !== 'online') return;
  const r = await db.prepare('SELECT active, left FROM rated WHERE game_id = ?').bind(gameId).first<{ active: number; left: string }>();
  if (!g.valid && r?.active) {
    const { results } = await db.prepare(`SELECT ${COLS.join(', ')} FROM rating_changes WHERE game_id = ?`).bind(gameId).all<ChangeRow>();
    try { await db.batch([...flip(db, gameId, 0, r.left, now), ...writes(db, results, -1)]); } catch (e) { console.error('syncRating', gameId, e); /* [Quin R1] usually: taken back already, at the same moment */ }
  } else if (g.valid && (!r || !r.active) && g.record) {
    const rg = await fromRecord(db, gameId, g.played_at, g.record, new Set(JSON.parse(r?.left ?? '[]') as number[]));
    if (!rg) return;
    if (!r) { await rateGame(db, rg, now); return; }
    const uids = [...new Set(rg.uids.filter((u): u is string => !!u))];
    const { results } = await db.prepare(`SELECT uid, games FROM ratings WHERE mode = '*' AND season = 'all' AND uid IN (${uids.map(() => '?').join(',')})`)
      .bind(...uids).all<{ uid: string; games: number }>();
    const played = new Map(results.map(x => [x.uid, x.games])), rows = changesFor(rg, u => played.get(u) ?? 0);
    try { await db.batch([...flip(db, gameId, 1, r.left, now), ...writes(db, rows, 1)]); } catch (e) { console.error('syncRating', gameId, e); /* usually: put back already */ }
  }
}

/** [Quin Q7] Valid online games with a record that were never rated (the room's rating failed): rated now, oldest first,
 *  a few per run (each is one batch). Their leavers are unknown: the host's removals still count (in the record). */
export async function rateMissed(db: D1Database, now: number) {
  const { results } = await db.prepare(`SELECT id, played_at, record FROM games g WHERE source = 'online' AND valid = 1 AND record IS NOT NULL
    AND played_at >= ? AND NOT EXISTS (SELECT 1 FROM rated r WHERE r.game_id = g.id) ORDER BY played_at LIMIT 5`).bind(RATED_FROM)
    .all<{ id: string; played_at: number; record: string }>();
  for (const g of results) {
    try {
      const rg = await fromRecord(db, g.id, g.played_at, g.record, new Set());
      if (!rg || !(await rateGame(db, rg, now)).length)  // [Quin R2] can't be rated (no replay, no account): set aside, once
        await db.prepare("INSERT INTO rated (game_id, at, active, left) VALUES (?, ?, 0, '[]') ON CONFLICT DO NOTHING").bind(g.id, now).run();
    } catch (e) { console.error('rateMissed', g.id, e); }
  }
}
/** Games before 1.7.0's release are rated by the recalculation (scripts/ratings.ts), not by the hourly catch-up. */
export const RATED_FROM = Date.UTC(2026, 11, 1);

/** [Quin R1] Switches a rated game to `to`, or makes its batch fail if another call switched it first. */
const flip = (db: D1Database, id: string, to: 0 | 1, left: string, now: number) => [
  db.prepare('DELETE FROM rated WHERE game_id = ? AND active = ?').bind(id, 1 - to),
  db.prepare('INSERT INTO rated (game_id, at, active, left) VALUES (?, ?, ?, ?)').bind(id, now, to, left),
];

/** A saved online game, from its record and seats, as the rating reads it. */
export async function fromRecord(db: D1Database, id: string, playedAt: number, record: string, left: Set<number>): Promise<RatedGame | null> {
  const r = replay(JSON.parse(record) as GameRecord);
  if (!r.ok) return null;
  const { results } = await db.prepare('SELECT seat, user_id FROM game_players WHERE game_id = ?').bind(id).all<{ seat: number; user_id: string | null }>();
  return { id, playedAt, s: r.state, uids: r.state.names.map((_, i) => results.find(x => x.seat === i)?.user_id ?? null), left };
}

/** His §11, Tier A: every online game again, in order, from 1,000. Pure: the caller writes (or only prints) the result. */
export function rateAll(games: RatedGame[]) {
  const played = new Map<string, number>(), rows: ChangeRow[] = [];
  const ratings = new Map<string, { uid: string; mode: string; season: string; rating: number; games: number; wins: number }>();
  for (const g of [...games].sort((a, b) => a.playedAt - b.playedAt)) {
    const ch = changesFor(g, u => played.get(u) ?? 0);
    for (const r of ch) {
      played.set(r.uid, (played.get(r.uid) ?? 0) + 1);
      for (const [mode, season] of [[r.mode, r.season], ['*', r.season], [r.mode, 'all'], ['*', 'all']]) {
        const k = `${r.uid}|${mode}|${season}`, x = ratings.get(k) ?? ratings.set(k, { uid: r.uid, mode, season, rating: RATING.start, games: 0, wins: 0 }).get(k)!;
        x.rating += r.change; x.games++; if (r.result === 'win') x.wins++;
      }
    }
    rows.push(...ch);
  }
  // all time = the highest season rating the account reached (never a sum of seasons); games and wins stay totals
  const best = new Map<string, number>();
  for (const x of ratings.values()) if (x.season !== 'all') best.set(`${x.uid}|${x.mode}`, Math.max(best.get(`${x.uid}|${x.mode}`) ?? 0, x.rating));
  for (const x of ratings.values()) if (x.season === 'all') x.rating = best.get(`${x.uid}|${x.mode}`) ?? x.rating;
  return { rows, ratings: [...ratings.values()] };
}

// ---------------------------------------------------------------- the boards (his §8, §10)

const season = (q: string | undefined, now: number) => (q === 'all' ? 'all' : seasonOf(now));
const ranked = `(SELECT games FROM ratings x WHERE x.uid = r.uid AND x.mode = '*' AND x.season = 'all') >= ${RATING.boardGames}`;
/** [Quin Q1] as the old board: only accounts that show themselves (Profile, "Show me on the board") and aren't banned */
const shown = (u: string) => `${u}.on_board = 1 AND ${u}.banned_at IS NULL`;

/** [His Q22] The bell's titles from the points rating: "Best player" is the top of the board (all modes, all time); "Best
 *  Mafia / Detective / Doctor" the best player of that role (§10.3; the Mafia with a power count as Mafia). Null: nobody
 *  yet. As 1.2.1's titles, a holder who is only tied keeps his title (`before`: today's holders). */
export async function ratingTitles(db: D1Database, before: Partial<Record<'best' | 'mafia' | 'det' | 'doc', string | null>> = {}) {
  const keep = (rows: { uid: string; k: number; k2: number }[], was: string | null | undefined) => {
    if (!rows.length) return null;
    const top = rows[0], held = rows.find(r => r.uid === was);
    return held && held.k === top.k && held.k2 === top.k2 ? held.uid : top.uid;
  };
  const { results: board } = await db.prepare(`SELECT r.uid, r.rating AS k, r.games AS k2 FROM ratings r JOIN users u ON u.id = r.uid WHERE r.mode = '*' AND r.season = 'all'
    AND r.games >= ? AND ${shown('u')} ORDER BY r.rating DESC, r.games DESC LIMIT 20`).bind(RATING.boardGames).all<{ uid: string; k: number; k2: number }>();
  const role = async (roles: string[], was: string | null | undefined) => keep((await db.prepare(`SELECT s.uid, SUM(s.perf) * 1.0 / SUM(s.games) AS k,
    SUM(s.wins) * 1.0 / SUM(s.games) AS k2 FROM role_stats s JOIN users u ON u.id = s.uid WHERE s.role IN (${roles.map(() => '?').join(',')}) AND ${shown('u')}
    GROUP BY s.uid HAVING SUM(s.games) >= ? ORDER BY k DESC, k2 DESC LIMIT 20`).bind(...roles, RATING.bestPlayerGames).all<{ uid: string; k: number; k2: number }>()).results, was);
  return { best: keep(board, before.best), mafia: await role(['mafia', 'godfather', 'framer', 'silencer'], before.mafia),
    det: await role(['detective'], before.det), doc: await role(['doctor'], before.doc) };
}

export const rankRoutes = new Hono<AppEnv>();

/** GET /v1/ranks?mode=*|classic|…&scope=global|friends&season=current|all: ordered by rating, the win rate beside it;
 *  only accounts with 10 rated games (§8.1); my own row and how many games I still need. */
rankRoutes.get('/', async c => {
  const db = c.env.DB, me = c.var.user, now = c.var.deps.now(), mode = c.req.query('mode') || '*', s = season(c.req.query('season'), now);
  const friends = c.req.query('scope') === 'friends';
  const mine = friends ? `AND (r.uid = ? OR r.uid IN (SELECT CASE WHEN a = ? THEN b ELSE a END FROM friendships WHERE (a = ? OR b = ?) AND status = 'accepted'))` : '';
  const { results } = await db.prepare(`SELECT r.uid, u.display AS name, r.rating, r.games, r.wins FROM ratings r JOIN users u ON u.id = r.uid
    WHERE r.mode = ? AND r.season = ? AND ${ranked} AND ${shown('u')} ${mine} ORDER BY r.rating DESC, r.games DESC, r.uid LIMIT 100`) // [S29 Quin Q4] uid: ties keep one order
    .bind(mode, s, ...(friends ? [me.id, me.id, me.id, me.id] : [])).all<{ uid: string; name: string; rating: number; games: number; wins: number }>();
  const all = await db.prepare(`SELECT games FROM ratings WHERE uid = ? AND mode = '*' AND season = 'all'`).bind(me.id).first<{ games: number }>();
  const own = await db.prepare('SELECT rating, games, wins FROM ratings WHERE uid = ? AND mode = ? AND season = ?').bind(me.id, mode, s).first<{ rating: number; games: number; wins: number }>();
  // [S29] my 1-based place on this same board: the rows that sort strictly before me, +1; null when I'm not on it
  // [Quin Q4, Q5] on the rows already: their order, no count; else count only the rows ahead (rating >= mine first, for the index)
  const at = results.findIndex(r => r.uid === me.id);
  let pos: number | null = at >= 0 ? at + 1 : null;
  if (at < 0 && own && (all?.games ?? 0) >= RATING.boardGames) {
    const x = await db.prepare(`SELECT (SELECT COUNT(*) FROM users u WHERE u.id = ? AND ${shown('u')}) AS ok, COUNT(*) AS n FROM ratings r JOIN users u ON u.id = r.uid
      WHERE r.mode = ? AND r.season = ? AND r.rating >= ? AND (r.rating > ? OR r.games > ? OR (r.games = ? AND r.uid < ?)) AND ${ranked} AND ${shown('u')} ${mine}`)
      .bind(me.id, mode, s, own.rating, own.rating, own.games, own.games, me.id, ...(friends ? [me.id, me.id, me.id, me.id] : [])).first<{ ok: number; n: number }>();
    if (x?.ok) pos = x.n + 1;
  }
  return c.json({
    mode, season: s, boardGames: RATING.boardGames,  // [Quin Q18] the app shows the rule from here (one copy)
    rows: results.map(r => ({ ...r, tier: tierOf(r.rating), me: r.uid === me.id })),
    me: { rating: own?.rating ?? RATING.start, tier: tierOf(own?.rating ?? RATING.start), games: own?.games ?? 0, wins: own?.wins ?? 0,
      toGo: Math.max(0, RATING.boardGames - (all?.games ?? 0)), pos },
  });
});

/** GET /v1/ranks/roles: the best player of each role (§10.3): 10 games in it, by average performance, ties by win rate. */
rankRoutes.get('/roles', async c => {
  const { results } = await c.env.DB.prepare(`SELECT s.role, s.uid, u.display AS name, s.games, s.wins, s.perf FROM role_stats s JOIN users u ON u.id = s.uid
    WHERE s.games >= ? AND ${shown('u')} ORDER BY s.role, (s.perf * 1.0 / s.games) DESC, (s.wins * 1.0 / s.games) DESC`).bind(RATING.bestPlayerGames)
    .all<{ role: string; uid: string; name: string; games: number; wins: number; perf: number }>();
  const by: Record<string, unknown[]> = {};
  for (const r of results) (by[r.role] ??= []).length < 10 && by[r.role].push({ uid: r.uid, name: r.name, games: r.games, wins: r.wins, avg: r.perf / r.games });
  return c.json({ roles: by });
});

/** GET /v1/ranks/player/:uid: a profile's rating, tier, season, and per role (§10.1); the best role from 5 games (§10.2). */
rankRoutes.get('/player/:uid', async c => {
  const db = c.env.DB, uid = c.req.param('uid'), now = c.var.deps.now();
  // [Quin Q1] someone who hides from the board (or is banned) shows his rating to himself only
  if (uid !== c.var.user.id && !(await db.prepare(`SELECT 1 FROM users u WHERE u.id = ? AND ${shown('u')}`).bind(uid).first())) throw new ApiErr(404, 'not_found');
  const r = await db.prepare(`SELECT season, rating, games, wins FROM ratings WHERE uid = ? AND mode = '*' AND season IN ('all', ?)`).bind(uid, seasonOf(now))
    .all<{ season: string; rating: number; games: number; wins: number }>();
  const { results: roles } = await db.prepare('SELECT role, games, wins, perf FROM role_stats WHERE uid = ? ORDER BY games DESC').bind(uid)
    .all<{ role: string; games: number; wins: number; perf: number }>();
  const row = (s: string) => r.results.find(x => x.season === s), all = row('all'), cur = row(seasonOf(now));
  const best = roles.filter(x => x.games >= RATING.bestRoleGames).sort((a, b) => b.perf / b.games - a.perf / a.games || b.wins / b.games - a.wins / a.games)[0];
  return c.json({
    all: { rating: all?.rating ?? RATING.start, tier: tierOf(all?.rating ?? RATING.start), games: all?.games ?? 0, wins: all?.wins ?? 0 },
    season: { season: seasonOf(now), rating: cur?.rating ?? RATING.start, tier: tierOf(cur?.rating ?? RATING.start), games: cur?.games ?? 0 },
    roles: roles.map(x => ({ role: x.role, games: x.games, wins: x.wins, avg: x.perf / x.games })),
    bestRole: best ? best.role : null,  // null: not enough games yet in any role (§10.2)
  });
});

/** GET /v1/ranks/game/:id: my change in a game (the end screen, P1): "+18 · Gold 1,214". */
rankRoutes.get('/game/:id', async c => {
  const db = c.env.DB, me = c.var.user;
  const ch = await db.prepare('SELECT change, result, mvp, mode, season FROM rating_changes WHERE game_id = ? AND uid = ?').bind(c.req.param('id'), me.id)
    .first<{ change: number; result: string; mvp: number; mode: string; season: string }>();
  if (!ch) throw new ApiErr(404, 'not_found');  // not rated (casual, unfinished, or before 1.7.0)
  const all = await db.prepare(`SELECT rating, games FROM ratings WHERE uid = ? AND mode = '*' AND season = 'all'`).bind(me.id).first<{ rating: number; games: number }>();
  return c.json({ ...ch, rating: all?.rating ?? RATING.start, tier: tierOf(all?.rating ?? RATING.start), placement: (all?.games ?? 0) <= RATING.placementGames });
});
