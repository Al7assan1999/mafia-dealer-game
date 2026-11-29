// Sprint 22 (1.5.0, D2): running totals for the board and the titles (migration 0016). A game that starts counting adds
// its seats once; one that stops counting takes them away once (the `counted` table decides). Every change is one SQL
// "add to the row", so two games ending at the same moment can't lose each other's numbers. The old app's games, and
// anything an admin changes (old players, claims), rebuild everything; so does the hourly job at 03:00 UTC, as a
// safety net (and to drop the day rows "Last 30 days" no longer needs).
import type { Role } from '@mafia/engine';
import { DAY, type Env } from './lib.ts';
import type { SGame } from './stats.ts';

export const ROLES: Role[] = ['mafia', 'doctor', 'detective', 'citizen', 'sniper', 'jester', 'bodyguard', 'hunter', 'mayor', 'watcher', 'killer', 'cupid'];
const NUM = ['n', 'g', 'w', 'sv', 'ct', 'fk', ...ROLES.flatMap(r => [`g_${r}`, `w_${r}`])];
/** One totals row: a player's (or '*': everyone's) numbers over some games. */
export interface Tot { k: string; uid: string | null; name: string; n: number; g: number; w: number; sv: number; ct: number; fk: number; roles: Record<Role, [number, number]> }

const sideOf = (r: Role) => (r === 'mafia' ? 'mafia' : r === 'jester' ? 'jester' : r === 'killer' ? 'killer' : 'citizens');
/** 1.4.0 (D8): each seat wins by its own result: the Lovers' win is the couple's, a draw nobody's. */
export const won = (g: SGame, i: number) => g.winner === 'lovers' ? !!g.ev.lovers?.includes(i) : g.winner === 'draw' ? false : g.winner === sideOf(g.seats[i].role);
export const dayOf = (at: number) => Math.max(1, Math.floor(at / DAY));
export const blank = (k: string, uid: string | null, name: string): Tot =>
  ({ k, uid, name, n: 0, g: 0, w: 0, sv: 0, ct: 0, fk: 0, roles: Object.fromEntries(ROLES.map(r => [r, [0, 0]])) as Tot['roles'] });

/** Adds one game into rows keyed by player (and '*'), times sign (−1 takes it away). */
export function addGame(into: Map<string, Tot>, g: SGame, sign = 1) {
  const star = into.get('*') ?? into.set('*', blank('*', null, '')).get('*')!;
  star.n += sign;
  g.seats.forEach((s, i) => {
    const p = into.get(s.key) ?? into.set(s.key, blank(s.key, s.userId, s.name)).get(s.key)!, x = won(g, i) ? sign : 0;
    for (const t of [p, star]) {
      t.g += sign; t.w += x; t.roles[s.role][0] += sign; t.roles[s.role][1] += x;
      if (g.ev.first === i) t.fk += sign;
      t.sv += sign * g.ev.saves.filter(q => q === i).length;
      t.ct += sign * g.ev.caught.filter(q => q === i).length;
    }
  });
}

const flat = (t: Tot) => [t.n, t.g, t.w, t.sv, t.ct, t.fk, ...ROLES.flatMap(r => t.roles[r])];
/** One atomic "add these numbers to the row" for (k, src, d). */
function upsert(db: D1Database, t: Tot, src: string, d: number) {
  return db.prepare(`INSERT INTO totals (k, src, d, uid, name, ${NUM.join(', ')}) VALUES (?, ?, ?, ?, ?, ${NUM.map(() => '?').join(', ')})
    ON CONFLICT (k, src, d) DO UPDATE SET uid = excluded.uid, name = excluded.name, ${NUM.map(c => `${c} = ${c} + excluded.${c}`).join(', ')}`)
    .bind(t.k, src, d, t.uid, t.name, ...flat(t));
}
const statements = (db: D1Database, g: SGame, sign: number) => {
  const m = new Map<string, Tot>();
  addGame(m, g, sign);
  return [...m.values()].flatMap(t => [upsert(db, t, g.source, 0), upsert(db, t, g.source, dayOf(g.playedAt))]);
};

/** An online or Wi-Fi game started or stopped counting (saved, marked valid or not, approved): its seats are added or
 *  taken away, once. `load` returns the game and whether it counts now (valid), or null if it's gone. */
export async function syncGame(env: Env, id: string, load: (id: string) => Promise<{ g: SGame; counts: boolean } | null>) {
  const db = env.DB, x = await load(id);
  if (!x) return;  // a deleted game: the nightly rebuild takes it away
  if (x.counts) {
    const r = await db.prepare('INSERT INTO counted (game_id, src, d) VALUES (?, ?, ?) ON CONFLICT DO NOTHING').bind(id, x.g.source, dayOf(x.g.playedAt)).run();
    if (r.meta.changes) await db.batch(statements(db, x.g, 1));
  } else if (await db.prepare('DELETE FROM counted WHERE game_id = ? RETURNING game_id').bind(id).first()) {
    await db.batch(statements(db, x.g, -1));
  }
}

/** Everything again from every game that counts (the old app's included); day rows only for the last 31 days. */
export async function rebuildTotals(env: Env, games: SGame[], now: number) {
  const db = env.DB, by = new Map<string, Map<string, Tot>>(), cut = dayOf(now) - 31;
  for (const g of games) for (const d of [0, dayOf(g.playedAt)]) {
    if (d && d < cut) continue;
    const key = `${g.source}|${d}`, m = by.get(key) ?? by.set(key, new Map()).get(key)!;
    addGame(m, g);
  }
  for (const src of ['online', 'wifi', 'old']) if (!by.has(`${src}|0`)) by.set(`${src}|0`, new Map([['*', blank('*', null, '')]]));  // built, even with no games
  const rows = [...by.entries()].flatMap(([key, m]) => { const [src, d] = key.split('|'); return [...m.values()].map(t => upsert(db, t, src, +d)); });
  const counted = games.filter(g => g.source !== 'old').map(g => db.prepare('INSERT INTO counted (game_id, src, d) VALUES (?, ?, ?)').bind(g.id, g.source, dayOf(g.playedAt)));
  // one transaction: nobody reads half-built totals (D1 batches are atomic)
  await db.batch([db.prepare('DELETE FROM totals'), db.prepare('DELETE FROM counted'), ...rows, ...counted]);
}

/** The totals for these sources: all time (days 0) or the last `days` days, summed per player; '*' is everyone
 *  (onlyStar: just that, for the averages: a few rows). */
export async function loadTotals(db: D1Database, srcs: string[], days: number, now: number, onlyStar = false) {
  const where = `${onlyStar ? "k = '*' AND " : ''}src IN (${srcs.map(() => '?').join(',')}) AND ${days ? 'd >= ?' : 'd = 0'}`;
  const { results, meta } = await db.prepare(`SELECT * FROM totals WHERE ${where}`).bind(...srcs, ...(days ? [dayOf(now) - days + 1] : [])).all<Record<string, number | string | null>>();
  const m = new Map<string, Tot>();
  for (const r of results) {
    const k = r.k as string, t = m.get(k) ?? m.set(k, blank(k, (r.uid as string) ?? null, r.name as string)).get(k)!;
    t.n += r.n as number; t.g += r.g as number; t.w += r.w as number; t.sv += r.sv as number; t.ct += r.ct as number; t.fk += r.fk as number;
    for (const x of ROLES) { t.roles[x][0] += r[`g_${x}`] as number; t.roles[x][1] += r[`w_${x}`] as number; }
  }
  return { players: m, star: m.get('*') ?? blank('*', null, ''), rowsRead: meta.rows_read ?? 0 };
}

/** Whether the totals were ever built (the first 1.5.0 board read builds them, E-D6). */
export const built = async (db: D1Database) => !!(await db.prepare("SELECT 1 FROM totals WHERE k = '*' LIMIT 1").first());
