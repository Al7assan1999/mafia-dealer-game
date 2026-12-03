# Sprint 24 PRD: a points rating, ranks, seasons, and the MVP by performance (1.7.0)

**[Ben · BA]** Input: his specification of 2026-12-01 ("Rating, Ranking, Leaderboard, and MVP System"), pasted in the chat.
I read it against the code and against production (read-only SELECTs). His spec asks that no value or rule be changed
without saying so first: **every difference is listed under "Where the spec and the game differ" and asked in Q1–Q20.**
Nothing is changed until he rules.

**Build on Opus:** a D1 migration, new D1 writes per game, a scheduled season job (Cloudflare billing).

## 1. What exists today (his deliverable 1)
**History** (D1 `games` + `game_players`; production on 2026-12-01):
- 88 games: 81 valid online, 2 valid Wi-Fi, 5 invalid. **Every one has its full record** (the dealt roles, every
  action in order, its time and its random draws), so each game can be replayed move by move.
- Per game: the mode (in the record), the player count (4–7 so far), each seat's role and account, alive at the end,
  the winner (citizens 49, mafia 31, jester 3), `played_at`. All 459 seats have an account; **8 accounts** in all.
- Modes played: Classic 47, Sniper 18, Jester 12, Avenger 4, Bodyguard 2.
- Also 99 games imported from the old app (`legacy_games`): roles, names and the winner, **no actions**.
- Nobody has been removed by a host in a valid game so far.

**The board today** (Sprint 22, rulings T1–T10): one list, the adjusted win rate (wins + 20 × average) ÷ (games + 20),
ranked from 5 games, "Provisional" under 10, filters by source (online / Wi-Fi / old app) and "Last 30 days"; "Best X"
per role; the MVP by points (T7) in both engines, shown on every end screen and in History. Running totals (`totals`,
migration 0016) feed it. There is no Friends board and no board per mode.

**The recalculation tier that applies (his §11): Tier A, and more.** The online records hold every vote, kill, save,
check, frame and silence, so both the rating **and** the performance points (and so the MVP) can be recomputed for
every past online game. Tier B's limit doesn't apply. The old app's 99 games have no actions and aren't online:
under his §7.1 they get no rating (Tier C for them: they stay a separate legacy statistic, as today).

## 2. The system as he specified it
Kept exactly as written unless a question below changes it:
- **Rating:** start 1,000; win/loss base per role (his §5 table), × the size multiplier (4–6 ×1.00, 7–10 ×1.25,
  11–15 ×1.50, 16–20 ×1.75), × 1.50 in a player's first 10 ranked games; −20 for leaving mid-game (no MVP, no
  performance); the MVP +5. One rounding rule, at the end (Q15).
- **Ranked:** online rooms only, completed, 4+ players. Pass-and-play and Wi-Fi record history as now, 0 points.
- **Boards:** ordered by rating, win rate shown beside it; Friends and Global; one per mode; 10 ranked games to appear.
- **Tiers:** Bronze < 1,000, Silver 1,000–1,199, Gold 1,200–1,399, Platinum 1,400–1,599, Master 1,600+.
- **Seasons:** monthly; the season rating resets to 1,000; the all-time rating never resets; both kept and shown.
- **Performance points** (his §9 table) for every player in every ranked game, kept apart from the rating; the MVP is
  the best of the winning side; no −2 for a check the Framer caused; the Jester's votes capped at +10.
- **Per role:** games, win rate, average performance; the best role on a profile from 5 games in it ("not enough
  games yet" otherwise); a global best player per role from 10 games, ties by win rate.
- **Audit:** every change stored with the game, role, result, base, each multiplier and the final change.
- **Recalculation:** a dry run first, idempotent (a game is applied once).

## 3. Where the spec and the game differ (each is a question)
1. **Modes.** The spec names four (Classic, Avenger, Sniper, Jester). The game has nine: + Bodyguard, All, Shadows,
   Lovers, Lone Wolves (Q1).
2. **Roles.** The spec has no values for the **Sniper** or the **Watcher**, which every Shadows, Lovers 17+ and All
   game deals (Q2).
3. **The Serial Killer's win.** The spec: "only when he is the sole remaining player". The game (his 1.4.0 ruling): he
   also wins as one of the last two with a non-Mafia, and he with one Mafia is a draw (Q3).
4. **The Mayor.** The spec: the Doctor can't protect him "on the night of the revelation". The game: never again after
   he reveals (Q4).
5. **Results the spec doesn't price:** a **draw** (the Serial Killer and one Mafia, or nobody left) and a **Lovers win**
   (a mixed couple: whose win is it?) (Q5, Q6).
6. **"Leaving a game in progress".** The game has no "leave": a phone can drop (the host may "Continue anyway", the
   player stays alive) or the host can **remove** a player. Which one is a "leave"? (Q7)
7. **⚠️ His own ruling T1 (2026-11-29): "the ranking measures how good you are … not a total that grows with games
   played."** Fixed points grow with games for anyone above a role's break-even. With **our own** results (Mafia win
   37%, the town 59%), the average change is **+3.5 a game for a Mafia** (30 × 0.37 − 12 × 0.63) and **+2.7 for a
   Citizen**: everyone climbs, and the board orders mostly by games played. Brad: Riot hard-reset its top tiers in
   2026 for exactly this ("grinding and early streaks"). The monthly reset limits it to a month, but the all-time
   rating keeps climbing (Q8).
8. **The MVP.** Sprint 22 shipped an MVP by points (T7) on every screen, in both engines, offline too. The spec's
   performance table is different (no votes for the Doctor, no "alive" for the town powers…). One MVP rule or two? (Q9)
9. **"Only online is ranked … to stop friends raising each other's ratings."** All 8 accounts are one group of friends,
   and online rooms are friends too: online-only doesn't stop that. It does stop Wi-Fi games counting (2 so far) (Q10).
10. **10 games to appear** replaces "ranked from 5, Provisional under 10" (S22 R7), and the 30-day filter (S22 R15)
   becomes the season (Q11).
11. **Boards' size.** 9 modes × Friends/Global × season/all-time = 36 lists. With 8 players and 81 games, most will be
   empty for months (Q12).

## 4. Ben's edge cases
| # | Case | Suggestion |
|---|---|---|
| E1 | A dead player on the winning side | A win (the side won), as the board counts it today |
| E2 | A player removed by the host | −20 only if Q7 says a removal is a leave; never MVP; no performance |
| E3 | The Jester voted out | He alone wins; everyone else loses; he is the MVP (the only winner) |
| E4 | A Lovers win with a Mafia lover | Both lovers win (their base by their own role); everyone else, Mafia or town, loses |
| E5 | A draw | 0 for everyone; no MVP (Q5) |
| E6 | A game the host abandons before the end | Not completed: no rating, as today's "invalid" |
| E7 | A game spanning midnight at the month's end | It counts in the season it **ended** in |
| E8 | Two players tie for MVP | Sprint 22's tie rules: fewer wrong votes, who stayed longest, seat |
| E9 | A Godfather "decisive vote" | When the Mafia were split and his pick was the kill |
| E10 | "A framed Citizen is voted out" | The day after the frame, the framed player is voted out and is not Mafia |
| E11 | The Silencer silences the Detective / Doctor / Mayor | +4 by the silenced player's role, known at the end |
| E12 | "Correct vote" for a Citizen | A vote for a player who is put out and is Mafia (the spec); a vote for a Mafia who isn't put out earns nothing (Q13) |
| E13 | A rating below 0 | Not reachable in practice; no floor unless he wants one (Brad asks about 800, Q14) |
| E14 | An old phone (1.6.x) | It reads the new board as today's fields allow: the rating as its "rate", the tier not shown (Q16) |
| E15 | A recalculation run twice | Idempotent: `counted`-style table per game and season |
| E16 | A game during placement that ends the placement | Its own ×1.5 applies (it is game 10) |

## 5. [BA] proposals (yours to accept or drop)
- **P1 [Brad]** The end screen shows "+18 · Gold 1,214" for each player of an online game.
- **P2 [Brad]** Price each role from our own win rates so that an average player of any role breaks even (fixes §3.7).
- **P3 [Brad]** A soft reset: the season starts at 1,000 + half the distance from 1,000, not at 1,000.
- **P4 [Brad]** Season rewards by the season's best tier, not the last day's.
- **P5 [Brad]** A dropped phone isn't a leave unless it stays gone 2 minutes; a host's removal is.
- **P6 [Ben]** Show the board for **All modes** first, with the per-mode boards one tap away, so 36 lists don't open
  empty.

## 6. Acceptance criteria (his §13, made testable)
**S24-1 · Rating** — AC1 every role's win and loss, every size band, placement, the leave penalty, the MVP +5, the
rounding rule, as named tests on the server; AC2 a finished online game writes each player's change with its audit row;
pass-and-play and Wi-Fi games write none; AC3 a 1.6.x phone in the room still plays.
**S24-2 · Performance and MVP** — AC1 his §9 table as tests (the Framer exception, the Jester's +10 cap, the MVP only
from the winning side); AC2 the same MVP in both engines on every saved test game (if Q9 keeps one rule).
**S24-3 · Boards** — AC1 Friends and Global per mode, by rating, win rate beside, 10 games to appear; AC2 tiers; AC3 the
monthly reset (a test across a month's end) leaves all-time alone; AC4 screens in English and Arabic, small phone,
large text.
**S24-4 · Per role** — AC1 games, win rate, average performance per role; best role from 5; best player per role from
10, ties by win rate.
**S24-5 · Recalculation** — AC1 a dry run on a copy of production prints every account's season and all-time rating;
AC2 run twice, nothing changes; AC3 only then applied, with his OK (a production write).
**S24-6 · Release** — 1.7.0; Danial's estimate of the new D1 writes per game and the season job against the free tier.

## 7. [David · Dev] What this changes
- **D1.** A migration: `ratings` (account, mode or '*', season or 'all', rating, games, wins), `rating_changes` (the
  audit row per player per game), `perf` (per player per game: role, performance points). Rollback written.
- **D2.** The constants in one place: `packages/engine/src/rating.ts` (the server computes ratings; the app only shows
  them). If Q9 keeps one MVP everywhere, the performance table goes in both engines (the phones show the MVP offline).
- **D3.** A game's rating is written when it is saved (the same moment `counted` is), and the nightly rebuild becomes
  the recalculation (replay every online game in order: idempotent by construction).
- **D4.** The season: a new month starts a new set of season rows; no job is needed (the first game of the month opens
  them), so the "reset" costs no scheduled work.
- **D5.** The board API grows `scope` (friends/global), `mode` and `season`; old phones get today's shape.

## Your questions
| # | Question | Ben's suggestion |
|---|---|---|
| **Q1** | Boards for all nine modes, or only the four in the spec (the others count in "All modes" only)? | All nine, plus an "All modes" board (P6) |
| **Q2** | The Sniper's and the Watcher's points? | Sniper +22 / −15, Watcher +20 / −15 (like the Detective and the Doctor) |
| **Q3** | The Serial Killer's win: as the game plays it (alone, or one of two with a non-Mafia)? | As the game plays it: the rating follows the game's result |
| **Q4** | The Mayor: keep the game's rule (no Doctor after he reveals); the spec's wording was a summary? | Keep the game's rule |
| **Q5** | A draw: 0 for everyone, no MVP? | Yes |
| **Q6** | A Lovers win: both lovers win by their own role's value, everyone else loses? | Yes |
| **Q7** | What is "leaving a game in progress": a host's removal, a phone gone 2 minutes, or both? | Both, with P5's 2 minutes |
| **Q8** | ⚠️ T1 said the ranking must not grow with games played; these points do (+2.7 to +3.5 a game on our results). Take the spec's values as they are, or P2 (price the roles from our win rates so an average player breaks even)? | **P2**, with the spec's values as the starting point and the change shown to you before the build |
| **Q9** | One MVP rule everywhere (his §9 replaces Sprint 22's T7, in both engines, offline too), or §9 for ranked games and T7 for casual ones? | One rule: §9 everywhere. Two MVP rules would confuse a group that plays both ways |
| **Q10** | Wi-Fi games ranked or not? The spec: not | As the spec: not ranked |
| **Q11** | 10 games to appear replaces "ranked from 5, Provisional under 10"; the season replaces "Last 30 days"? | Yes, both |
| **Q12** | Season and all-time on every board, or the season by default and all-time one tap away? | Season by default |
| **Q13** | A Citizen's "correct vote": only when the vote puts a Mafia out, or any vote for a Mafia? | Only when it puts him out (the spec) |
| **Q14** | A floor (no one below 800)? | No floor |
| **Q15** | The rounding: round the final change once, half away from zero (+52.5 → +53, −17.5 → −18)? | Yes |
| **Q16** | Old phones (1.6.x): the rating shown where they show the rate, until they update? | Yes |
| **Q17** | P1 the points on the end screen? | Yes |
| **Q18** | P3 soft reset, or the spec's full reset to 1,000? | The spec's full reset first; look again after two seasons |
| **Q19** | P4 season rewards? There are no rewards yet | Later |
| **Q20** | Scope: everything above in one sprint, or the rating, boards and recalculation now, the per-role lists and seasons next? | One sprint, built on Opus; it is one system and the recalculation must see all of it |

## Appendix: the role values under P2 (Q8), for his OK before the build
**Our online games (2026-12-01, read-only):** town seats won 180 of 308 (58.4%): Citizen 92/160, Doctor 48/81,
Detective 23/43, Sniper 13/16, Hunter 2/4, Bodyguard 2/4. Mafia seats won 48 of 125 (38.4%). Jester 3 of 12; no
Serial Killer, Cupid, Mayor or Watcher games yet.

**The rule (Ben):** keep his losses and his order of roles; multiply each side's wins by one factor so that a player of
average skill on that side breaks even (factor = loss × (1 − p) ÷ (Citizen-or-Mafia win × p), p = the side's win rate).
Town × 0.712, Mafia × 0.642. The Jester and the Serial Killer keep his values until each has 30 games (too few to price).

| Role | His win / loss | P2 win / loss |
|---|---|---|
| Citizen | +15 / −15 | **+11** / −15 |
| Doctor | +20 / −15 | **+14** / −15 |
| Detective | +22 / −15 | **+16** / −15 |
| Mayor | +22 / −18 | **+16** / −18 |
| Bodyguard | +22 / −15 | **+16** / −15 |
| Hunter | +20 / −15 | **+14** / −15 |
| Cupid | +20 / −15 | **+14** / −15 |
| Sniper (Q2) | +22 / −15 | **+16** / −15 |
| Watcher (Q2) | +20 / −15 | **+14** / −15 |
| Mafia | +30 / −12 | **+19** / −12 |
| Godfather | +32 / −12 | **+21** / −12 |
| Framer | +28 / −12 | **+18** / −12 |
| Silencer | +28 / −12 | **+18** / −12 |
| Jester | +40 / −20 | +40 / −20 (until 30 games) |
| Serial Killer | +45 / −20 | +45 / −20 (until 30 games) |

Average change a game for an average player, before the size multiplier: his values +2.7 (town) and +3.5 (Mafia);
P2 about 0 on both sides. A better-than-average player still climbs; a long record of average play no longer does (T1).
