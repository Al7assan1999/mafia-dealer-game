# Sprint 24 report: 1.7.0, the points rating

Documents:
- His specification of 2026-12-01 (pasted in the chat).
- PRD and rulings Q1–Q20, with the role values in its appendix: `docs/sprint-24-prd.md`.
- Decisions: `docs/decisions.md` (2026-12-01).
- Built on Opus by the main session (a D1 migration, new D1 writes per game).

## What a player gets
- **A rating that rises and falls.** Everyone starts at 1,000. A win adds points and a loss takes them away, by role: harder roles win more and lose less (the P2 values, his Q8). The size of the game multiplies it (×1 to ×1.75). The first 10 rated games count ×1.5 (placement). Leaving a game costs −20. The MVP gets +5.
- **Online games only.** Pass-and-play and Wi-Fi games keep their history and change no rating.
- **The board, by rating, with the win rate beside it:**
  - this season or all time;
  - Friends or Everyone;
  - all modes, or one of the nine;
  - from 10 rated games;
  - a tier on every row: Bronze, Silver, Gold, Platinum, Master.
- **Monthly seasons.** The season rating starts again at 1,000 each month, at midnight Gulf time; the all-time rating never resets.
- **Best by role.** The best player of each role (10 games in it), by average performance points.
- **Profiles** show the rating all time and this season, the tier, and the best role (5 games in it), or "Not enough games yet".
- **The online end screen** shows "+18 · Gold 1214" (also "left the game" and "placement game").
- **The MVP** is the winner with the most performance points (his §9). The reasons are worded in English and Arabic.
- **Home's "Best player"** is the top of the points board.
- **A game marked "doesn't count"** takes its points back; marked as counting again, they come back.
- **Someone who hides from the board** (Profile) or is banned is on no board and no list.

## The recalculation (his §11)
- **Tier A applies, and more.** Every online game has its full record, so the rating **and** the performance points are recalculated from the first game.
- **The dry run on production, read-only, 2026-12-02:** 81 online games, 81 replayed, 0 refused, 445 rating changes.

  | Player | Rating | Tier | Games |
  |---|---|---|---|
  | Farouq | 1370 | Gold | 57 |
  | Alhassan | 1334 | Gold | 80 |
  | Sami | 1316 | Gold | 81 |
  | Fater | 1042 | Silver | 57 |
  | AbdHourani | 1022 | Silver | 19 |
  | Dareer | 988 | Bronze | 49 |
  | Maher AL Sairawan | 899 | Bronze | 55 |
  | mohammed halawa | 892 | Bronze | 47 |

  All eight have 10 games or more, so all are on the board.
- **Applying it** (`server/scripts/out/ratings-apply.sql`, idempotent: it empties and refills) needs his OK, **after** the deploy creates the tables. The runbook is in `server/scripts/ratings.ts`: dry run again right before, a quiet hour, a copy first.
- **The old app's 99 imported games** have no actions and weren't online: no rating (Tier C for them). They stay a legacy statistic.

## Test results
| Suite | Result |
|---|---|
| Engine, TypeScript | **146 passed**, typecheck clean; new `s24.test.ts`, MVP tests rewritten to §9 values (`s20`, `s22`, `rules`, `s18`) |
| Engine, Dart | **34 passed**, analyzer clean; new `s24_test.dart`; the same MVP as TypeScript on every saved test game (`mvp.json`, regenerated) |
| Server | **151 passed**, typecheck clean; new `sprint24.test.ts` (14), the title tests rewritten to the rating (`hotfix121`, `sprint8`): rating, placement, draw, removal, recalculation and seasons, a real online game with a leaver, away-then-killed, hidden accounts, "doesn't count" twice at once, the MVP never a leaver |
| App | **284 passed**, analyzer clean; new `s24_ui_test.dart`; old board tests removed (the board they tested is gone), others rewritten |

**What each layer proves:** the engine tests prove the values and the §9 points, in both engines alike. The server tests prove the rating, the boards and the leaves against the test runtime. The widget tests prove the screens against a fake server. **Not tried for real:** no emulator run, no real phone dropping its connection, and the recalculation has not been applied.

## QA ↔ Dev
**Quin's first review (19 findings).**
- **Blocks, all fixed:**
  - Q1: hidden and banned accounts were on the boards.
  - Q2: a game marked "doesn't count" kept its points.
  - Q3: a phone that dropped just before its player died cost −20.
- **Should-fix:**
  - Fixed:
    - Q4: a silent phone was never a leave.
    - Q5: a leaver could be MVP.
    - Q6: History named another MVP. Partly fixed: the list's reasons still use Mafia-level numbers for a Godfather (a nit).
    - Q7: a failed rating was never retried.
    - Q8: the Bodyguard scored for covering the Mafia.
    - Q11: the recalculation apply could lose games.
    - Q18: the app had its own copy of "10".
  - For him: Q9 (old phones' board; the old titles) and Q10 (the 10-game rule on the season and mode boards; Ben: his §7.3 says "any leaderboard", so it stays).
- **Notes, in his questions:** Q12–Q17 and Q19.

**The re-check:** all 9 fixes confirmed (Q4 is in the code but has no test of its own). The fixes opened:
- R1, two "doesn't count" at once took points back twice: fixed, tested.
- R2, games the hourly catch-up can't rate blocked it: fixed.
- R3, the recalculation dropped the leavers of games that don't count: fixed.
- R4–R6: notes.

**The final check** (after his rulings): R1–R3, the rating titles and Gulf-time seasons all confirmed. One new should-fix, N1: marking a game "doesn't count" worked the titles out before taking its points back. Fixed by swapping the two calls. One nit, R1's silent error: it now logs.

Findings raised: 27. Reached the user before QA caught them: **0**.

## [Ben · BA] Acceptance review
| AC | Verdict | Evidence |
|---|---|---|
| S24-1 AC1 values, bands, placement, leave, MVP, rounding | Accepted | engine `s24` "§5…", "§6…"; server "placement ends after 10…" |
| S24-1 AC2 audit rows; casual games none | Accepted | server "every seat's change… once only"; Wi-Fi never calls the rating (code) |
| S24-1 AC3 1.6.x phones still play | Accepted, with a caveat | the room test at 1.6.0's build; History sends older phones only the reasons they can word. A 1.6.x end screen shows the 1.5.0 MVP (another rule) |
| S24-2 AC1 §9, the Framer exception, the Jester's cap, winners only | Accepted | engine `s24` "§9 in play", "§9.1…"; server "[Q5]" |
| S24-2 AC2 the same MVP in both engines | Accepted | Dart `s22`/`s24` against `mvp.json`, `records-s24.json` |
| S24-3 AC1 boards | Accepted | server "10 rated games to appear…", "[Q1]"; app `s24_ui` board test |
| S24-3 AC2 tiers | Accepted | engine "§8.2 tiers…" |
| S24-3 AC3 the monthly reset | Accepted | server "§11… a season starts at 1,000" |
| S24-3 AC4 EN/AR small phone | Accepted | app `s22` Arabic small-phone test (now the points board), `s24_ui` Arabic reasons |
| S24-4 AC1 per role | Accepted | server "the best role from 5…" |
| S24-5 AC1 dry run | Accepted | the table above |
| S24-5 AC2 twice, nothing changes | Accepted on reading | the SQL empties and refills; not run on a copy yet (runbook step 3) |
| S24-5 AC3 only with his OK | Pending | his OK after the deploy |
| S24-6 release | Pending Danial | |

**Ben's own find (neither Dev nor QA raised it):** the boards order everyone by one rating, but **the P2 values rest on 81 games among 8 friends**. A role's win rate moves a lot with a few games (the Sniper's 13 of 16). Ben suggests looking at the values again after each season, from the season's own results. That needs his OK each time, since values change only with his word. This goes to him as Q25.

## Challenge log
| Who | Challenged | About | How it ended |
|---|---|---|---|
| Quin | David | Q1, Q2, Q3 (blocks) | Fixed with tests |
| Quin | David | Q4–Q8, Q11, Q18 | Fixed (Q6 partly) |
| Quin | David | R1, R2, R3 (what the fixes broke) | Fixed; R1 tested |
| Quin | David | N1: the titles read the rating before a "doesn't count" took it back | Fixed (order swapped) |
| Quin | Ben | Q10, the 10-game gate on season boards | **Ben held:** his §7.3 says "any leaderboard"; Quin accepted, on condition it goes in the report |
| Quin | Ben | Q9a: Q16 signed off but not built | **Ben owns it:** the deviation needed his word before the build, not after. It goes to him as Q21 |
| David | Ben | the old board's tests | Removed with Ben's agreement: the screen they tested is gone, and `s24_ui` tests the new one |

## His rulings (2026-12-03, Q21–Q25 as suggested)
- **Q21:** 1.6.x phones keep the old win-rate board until they update.
- **Q22:** the bell's titles follow the rating. "Best player" is the top of the board; "Best Mafia / Detective / Doctor" is the best player of that role (the Mafia with a power count as Mafia). "Killed first" stays the totals'. The first switch is quiet (no "you lost a title" for the change of rule). Test: server "his Q22…".
- **Q23:** seasons turn at midnight Gulf time (UTC+3) (`RATING.seasonUtcOffsetH`). Tests: engine "§8.2…", server "§11…".
- **Q24:** the performance rules Ben filled in stay as built.
- **Q25:** the role values are looked at again after each season, and change only with his word.
- **Done (2026-12-03):** the two Google Play app changes. The privacy link is in Settings → More (`play_privacy_test.dart`), and the Play build drops `REQUEST_INSTALL_PACKAGES` and runs with `SELF_UPDATE=false` (`release.yml`). Follow-ups for the Play build (footer, push topics) went into the next small release; see `docs/play-setup.md`.

## What only a playtest can show
- Real phones locking during a long day: does anyone alive get −20?
- "+18 · Gold 1214" and "−20" in Arabic, right to left, on a small phone.
- A mixed room of 1.6.x and 1.7.0: two end screens naming different MVPs.
- The first month's board: everyone near 1,000.

## [Danial · Release] Go / no-go
- **His questions are answered (Q21–Q25).** Go once CI is green on the commit to release, and the run number for 1.7.0 is known (no new gate: 1.7.0 adds no role or mode).
- **The migration only adds tables, with a rollback** (`rollbacks/0017_ratings.sql`; the Worker first, then the rollback).
- **Cloudflare:**
  - A game's end adds one rating batch of about 10 statements and 1 SELECT.
  - A 20-player game end is about 45 D1 queries in one invocation, against the Free plan's 50: close. To be measured on a real game (Quin Q17).
  - The Paid plan (his R14, launch day) lifts it to 1,000.
  - The hourly catch-up reads one indexed query.
- **Order:** deploy (CI applies 0017, then the Worker); then the dry run again; then his OK to apply the recalculation; then release the app.
