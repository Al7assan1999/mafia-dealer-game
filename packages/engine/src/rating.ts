// 1.7.0 (Sprint 24, docs/sprint-24-prd.md): the points rating and the performance points. Every value, multiplier,
// threshold and tier boundary lives here, once (his §12.2). The server rates online games with it; the phones use the
// performance points for the MVP. The Dart engine mirrors PERF and perf() (a parity test holds them equal).
import type { Role, Stats, Winner } from './types.ts';

/** A seat's role for the rating: the Mafia with a power are their own roles. */
export type RateRole = 'citizen' | 'doctor' | 'detective' | 'mayor' | 'bodyguard' | 'hunter' | 'cupid' | 'sniper' | 'watcher'
  | 'mafia' | 'godfather' | 'framer' | 'silencer' | 'jester' | 'killer';

/** Win and loss per role (his §5, with P2: each side's wins scaled so an average player breaks even, PRD appendix;
 *  the Sniper and the Watcher: his Q2 ruling; the Jester and the Serial Killer as he wrote them until 30 games each). */
export const BASE: Record<RateRole, { win: number; loss: number }> = {
  citizen: { win: 11, loss: -15 }, doctor: { win: 14, loss: -15 }, detective: { win: 16, loss: -15 }, mayor: { win: 16, loss: -18 },
  bodyguard: { win: 16, loss: -15 }, hunter: { win: 14, loss: -15 }, cupid: { win: 14, loss: -15 }, sniper: { win: 16, loss: -15 },
  watcher: { win: 14, loss: -15 },
  mafia: { win: 19, loss: -12 }, godfather: { win: 21, loss: -12 }, framer: { win: 18, loss: -12 }, silencer: { win: 18, loss: -12 },
  jester: { win: 40, loss: -20 }, killer: { win: 45, loss: -20 },
};
export const RATING = {
  start: 1000,
  /** players in the game -> multiplier (his §6) */
  size: [{ upTo: 6, x: 1 }, { upTo: 10, x: 1.25 }, { upTo: 15, x: 1.5 }, { upTo: 20, x: 1.75 }],
  placementGames: 10, placementX: 1.5,   // the first 10 ranked games (§7.3)
  leave: -20,                            // leaving a game in progress (§7.2): no multipliers
  mvpBonus: 5,                           // §9.3
  boardGames: 10,                        // ranked games to appear on a board (§8.1)
  bestRoleGames: 5, bestPlayerGames: 10, // §10.2, §10.3
  minPlayers: 4,
  /** a phone gone this long while alive has left the game (Q7, P5) */
  goneMs: 2 * 60_000,
  seasonUtcOffsetH: 3,                   // seasons turn at midnight Gulf time (his Q23)
};
/** Tiers, lowest first (§8.2): a rating at or above `from` is that tier. */
export const TIERS = [{ tier: 'bronze', from: -Infinity }, { tier: 'silver', from: 1000 }, { tier: 'gold', from: 1200 },
  { tier: 'platinum', from: 1400 }, { tier: 'master', from: 1600 }] as const;
export type Tier = (typeof TIERS)[number]['tier'];
export const tierOf = (rating: number): Tier => [...TIERS].reverse().find(t => rating >= t.from)!.tier;

/** Performance points (his §9; 2026-12-09, Muse's MVP fix: every town role but the Mayor gets the vote and alive
 *  points, a save 4, a miss −1). */
export const PERF = {
  citizenVote: 4, citizenAlive: 3, check: 5, badCheck: -1, save: 4, mayorVote: 4, guard: 7, hunt: 7, couple: 6,
  mafiaKill: 5, mafiaAlive: 3, godfatherKill: 6, decisive: 3, framedOut: 6, silenceKey: 4, silence: 2,
  jesterVote: 2, jesterVoteCap: 10, jesterOut: 20, skKill: 6,
};

/** The single rounding rule (Q15): the final change, once, half away from zero (+52.5 -> +53, -17.5 -> -18). */
export const roundChange = (x: number) => Math.sign(x) * Math.round(Math.abs(x)) + 0;  // + 0: never -0

/** The season a game counts in: the month it ended in (E7), 'YYYY-MM', by Gulf time (his Q23: UTC+3, when the group plays). */
export const seasonOf = (endedAt: number) => new Date(endedAt + RATING.seasonUtcOffsetH * 3600_000).toISOString().slice(0, 7);

export const sizeX = (players: number) => RATING.size.find(b => players <= b.upTo)?.x ?? RATING.size.at(-1)!.x;

/** A seat's rating role. */
export function rateRole(role: Role, seat: number, seats: { sheikh?: number; framer?: number; silencer?: number }): RateRole {
  if (role === 'mafia') return seat === seats.sheikh ? 'godfather' : seat === seats.framer ? 'framer' : seat === seats.silencer ? 'silencer' : 'mafia';
  return role;
}

/** Who won (his §4–5): the side the winner names; a Lovers win is the couple's alone; a draw nobody's. */
export function winners(winner: Winner, roles: Role[], lovers?: [number, number]): Set<number> {
  const town = (r: Role) => r !== 'mafia' && r !== 'jester' && r !== 'killer';
  const seats = roles.map((_, i) => i);
  if (winner === 'lovers') return new Set(lovers ?? []);
  if (winner === 'draw') return new Set();
  return new Set(seats.filter(i => winner === 'mafia' ? roles[i] === 'mafia' : winner === 'citizens' ? town(roles[i]) : roles[i] === winner));
}

export type RateResult = 'win' | 'loss' | 'draw' | 'left';
export interface Change { role: RateRole; result: RateResult; base: number; size: number; place: number; mvp: number; change: number }

/** One seat's rating change for one game (§4: base, then size, then placement; one rounding; then the MVP's +5). */
export function ratingChange(role: RateRole, result: RateResult, players: number, placement: boolean, isMvp: boolean): Change {
  if (result === 'left') return { role, result, base: RATING.leave, size: 1, place: 1, mvp: 0, change: RATING.leave };
  if (result === 'draw') return { role, result, base: 0, size: 1, place: 1, mvp: 0, change: 0 };
  const base = result === 'win' ? BASE[role].win : BASE[role].loss, size = sizeX(players), place = placement ? RATING.placementX : 1;
  const mvp = isMvp ? RATING.mvpBonus : 0;
  return { role, result, base, size, place, mvp, change: roundChange(base * size * place) + mvp };
}

export type PerfPart = 'votes' | 'alive' | 'caught' | 'badCheck' | 'saves' | 'mayorVotes' | 'guards' | 'hunt' | 'couple' | 'hits'
  | 'decisive' | 'framed' | 'silenceKey' | 'silence' | 'jesterVotes' | 'votedOut' | 'skKills';
export interface Game { winner: Winner; roles: Role[]; alive: boolean[]; stats: Stats; sheikh?: number }

/** Each seat's performance points with what they were for (§9). A removed player has none. */
export function perf(g: Game): { k: PerfPart; n: number; pts: number }[][] {
  const st = g.stats, P = PERF, won = winners(g.winner, g.roles, st.lovers), removed = new Set(st.removed ?? []);
  return g.roles.map((r, i) => {
    if (removed.has(i)) return [];
    const rr = rateRole(r, i, { sheikh: g.sheikh }), out: { k: PerfPart; n: number; pts: number }[] = [];
    const add = (k: PerfPart, n: number, each: number) => { if (n) out.push({ k, n, pts: n * each }); };
    const mine = <T extends unknown[]>(xs: T[] | undefined) => (xs ?? []).filter(x => x[0] === i);
    if (r !== 'mafia' && r !== 'jester' && r !== 'killer' && r !== 'mayor') {  // the town (the Mayor has his own vote points)
      add('votes', mine(st.votes).filter(([, q]) => g.roles[q] === 'mafia').length, P.citizenVote);
      add('alive', g.alive[i] ? 1 : 0, P.citizenAlive);
    }
    if (r === 'detective') {
      add('caught', mine(st.checks).filter(x => x[2] === 'hit').length, P.check);
      add('badCheck', mine(st.checks).filter(x => x[2] === 'miss').length, P.badCheck);  // never a framed check (§9.1)
    }
    if (r === 'doctor') add('saves', (st.saves ?? []).filter(x => x === i).length, P.save);
    if (r === 'mayor') add('mayorVotes', mine(st.mayorVotes).filter(([, q]) => g.roles[q] === 'mafia').length, P.mayorVote);
    // [Quin Q8] "takes the Mafia hit": only a hit meant for the town (a Mafia he covered from the Sniper earns nothing, as [S22 Q14])
    if (r === 'bodyguard') add('guards', mine(st.guards).filter(([, q]) => g.roles[q] !== 'mafia' && g.roles[q] !== 'killer').length, P.guard);
    if (r === 'hunter') add('hunt', mine(st.hunts).filter(([, q]) => q != null).length, P.hunt);
    if (r === 'cupid' && st.lovers && st.lovers.every(x => won.has(x))) add('couple', 1, P.couple);
    if (rr === 'mafia') { add('hits', mine(st.hits).length, P.mafiaKill); add('alive', g.alive[i] ? 1 : 0, P.mafiaAlive); }
    if (rr === 'godfather') { add('hits', mine(st.hits).length, P.godfatherKill); add('decisive', (st.decisive ?? []).filter(x => x === i).length, P.decisive); }
    if (r === 'mafia') add('framed', mine(st.framedOut).length, P.framedOut);  // only the Framer has any
    if (r === 'mafia') {
      const key = (q: number) => g.roles[q] === 'detective' || g.roles[q] === 'doctor' || g.roles[q] === 'mayor';
      add('silenceKey', mine(st.silences).filter(([, q]) => key(q)).length, P.silenceKey);
      add('silence', mine(st.silences).filter(([, q]) => !key(q)).length, P.silence);
    }
    if (r === 'jester') {
      const v = mine(st.jesterVotes).reduce((a, [, n]) => a + n, 0);
      if (v) out.push({ k: 'jesterVotes', n: v, pts: Math.min(v * P.jesterVote, P.jesterVoteCap) });
      add('votedOut', g.winner === 'jester' && won.has(i) ? 1 : 0, P.jesterOut);
    }
    if (r === 'killer') add('skKills', mine(st.skKills).length, P.skKill);
    return out;
  });
}
export const total = (parts: { pts: number }[]) => parts.reduce((a, x) => a + x.pts, 0);
