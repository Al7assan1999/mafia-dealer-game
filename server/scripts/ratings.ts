// Sprint 24 (1.7.0), his §11: the recalculation from the game history, Tier A (every online game has its record).
// Reads production READ-ONLY (SELECTs through wrangler), replays every valid online game in order, prints the result
// (the dry run), and writes the SQL that would apply it. Nothing is written to production by this script.
//   node scripts/ratings.ts                 -> the dry run, and scripts/out/ratings-apply.sql
//   npx wrangler d1 execute mafia-dealer-game --remote --file scripts/out/ratings-apply.sql   (only with his OK)
// The SQL empties the four rating tables first, so running it twice gives the same result (idempotent).
// [Quin Q11] Applying, in order: (1) run this dry run again right before, so it holds every game; (2) apply in a quiet
// hour (no game ending); (3) try the file on a copy first (wrangler d1 export, then execute --local on it). A game that
// ends between the dry run and the apply loses its live rating, and the hourly catch-up (rateMissed) rates it again.
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { RATING, replay, seasonOf, tierOf, type GameRecord } from '@mafia/engine';
import { rateAll, type RatedGame } from '../src/ratings.ts';

const q = (sql: string) => {
  if (!/^\s*SELECT\s/i.test(sql) || sql.includes('"')) throw new Error('read-only SELECTs only');
  const out = execFileSync(`npx wrangler d1 execute mafia-dealer-game --remote --json --command "${sql.replace(/\s+/g, ' ')}"`, { encoding: 'utf8', shell: true, maxBuffer: 1 << 28 });
  return JSON.parse(out)[0].results as Record<string, unknown>[];
};

const games = q(`SELECT id, played_at, record FROM games WHERE source = 'online' AND valid = 1 AND record IS NOT NULL ORDER BY played_at`);
const seats = q(`SELECT gp.game_id, gp.seat, gp.user_id, u.display FROM game_players gp JOIN games g ON g.id = gp.game_id LEFT JOIN users u ON u.id = gp.user_id
  WHERE g.source = 'online' AND g.valid = 1`);
// seats that left a game, as rated live (none before 1.7.0: the history only knows the host's removals)
let leftRows: Record<string, unknown>[] = [];
try { leftRows = q(`SELECT game_id, left FROM rated`); } catch { /* before migration 0017 */ }  // [Quin Q2] kept even while a game doesn't count
const names = new Map(seats.map(s => [s.user_id as string, s.display as string]));

const rated: RatedGame[] = [], refused: string[] = [];
for (const g of games) {
  const r = replay(JSON.parse(g.record as string) as GameRecord);
  if (!r.ok) { refused.push(`${g.id}: ${r.error}`); continue; }
  const mine = seats.filter(s => s.game_id === g.id), uids = r.state.names.map((_, i) => (mine.find(s => s.seat === i)?.user_id as string | null) ?? null);
  rated.push({ id: g.id as string, playedAt: g.played_at as number, s: r.state, uids,
    left: new Set(JSON.parse((leftRows.find(x => x.game_id === g.id)?.left as string) ?? '[]') as number[]) });
}
const { rows, ratings } = rateAll(rated), now = Date.now(), season = seasonOf(now);

console.log(`Dry run, ${new Date(now).toISOString()}: ${games.length} online games, ${rated.length} replayed, ${refused.length} refused, ${rows.length} rating changes.`);
for (const x of refused) console.log('  refused ' + x);
const all = ratings.filter(r => r.mode === '*' && r.season === 'all').sort((a, b) => b.rating - a.rating);
console.log(`\nAll modes, all time (board from ${RATING.boardGames} games):`);
console.log('  account            rating  tier       games  wins  board');
for (const r of all) console.log(`  ${(names.get(r.uid) ?? r.uid).padEnd(18)} ${String(r.rating).padStart(6)}  ${tierOf(r.rating).padEnd(9)} ${String(r.games).padStart(6)} ${String(r.wins).padStart(5)}  ${r.games >= RATING.boardGames ? 'yes' : 'no'}`);
console.log(`\nThis season (${season}):`);
for (const r of ratings.filter(x => x.mode === '*' && x.season === season).sort((a, b) => b.rating - a.rating))
  console.log(`  ${(names.get(r.uid) ?? r.uid).padEnd(18)} ${String(r.rating).padStart(6)}  ${tierOf(r.rating).padEnd(9)} ${String(r.games).padStart(6)}`);

// the SQL to apply (his OK first): empty, then fill, as one file
const v = (x: unknown) => (x === null ? 'NULL' : typeof x === 'number' ? String(x) : `'${String(x).replace(/'/g, "''")}'`);
const roleStats = new Map<string, { uid: string; role: string; games: number; wins: number; perf: number }>();
for (const r of rows) {
  const k = `${r.uid}|${r.role}`, x = roleStats.get(k) ?? roleStats.set(k, { uid: r.uid, role: r.role, games: 0, wins: 0, perf: 0 }).get(k)!;
  x.games++; if (r.result === 'win') x.wins++; x.perf += r.perf;
}
const sql = [
  '-- Sprint 24: the rating from the online history (scripts/ratings.ts). Empties and refills the rating tables: idempotent.',
  'DELETE FROM rating_changes;', 'DELETE FROM ratings;', 'DELETE FROM role_stats;', 'DELETE FROM rated;',
  ...rated.map(g => `INSERT INTO rated (game_id, at, left) VALUES (${v(g.id)}, ${now}, ${v(JSON.stringify([...g.left].sort((a, b) => a - b)))});`),
  // [Quin R3] a game that doesn't count keeps its leavers, inactive, for the day it counts again
  ...leftRows.filter(x => !rated.some(g => g.id === x.game_id)).map(x => `INSERT INTO rated (game_id, at, active, left) VALUES (${v(x.game_id)}, ${now}, 0, ${v(x.left)});`),
  ...rows.map(r => `INSERT INTO rating_changes (game_id, uid, seat, mode, season, role, result, base, size, place, mvp, change, perf, played_at) VALUES (${
    [r.game_id, r.uid, r.seat, r.mode, r.season, r.role, r.result, r.base, r.size, r.place, r.mvp, r.change, r.perf, r.played_at].map(v).join(', ')});`),
  ...ratings.map(r => `INSERT INTO ratings (uid, mode, season, rating, games, wins) VALUES (${[r.uid, r.mode, r.season, r.rating, r.games, r.wins].map(v).join(', ')});`),
  ...[...roleStats.values()].map(r => `INSERT INTO role_stats (uid, role, games, wins, perf) VALUES (${[r.uid, r.role, r.games, r.wins, r.perf].map(v).join(', ')});`),
].join('\n') + '\n';
mkdirSync(new URL('./out/', import.meta.url), { recursive: true });
writeFileSync(new URL('./out/ratings-apply.sql', import.meta.url), sql);
console.log(`\nWrote scripts/out/ratings-apply.sql (${sql.split('\n').length - 1} lines). Not applied.`);
