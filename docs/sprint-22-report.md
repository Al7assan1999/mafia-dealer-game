# Sprint 22 report: 1.5.0, fair stats, ready for the public, testing by roles

Documents:
- PRD and rulings R1–R16: `docs/sprint-22-prd.md`.
- Stats research and rulings T1–T10: `docs/sprint-22-stats-research.md`.
- Decisions: `docs/decisions.md` (2026-11-27 and 2026-11-29).
- Part B (All gets every role) moved to Sprint 23 (R1).

## What a player gets
**A fair board**
- The rank is an adjusted win rate: everyone starts with 20 average games, so 4 of 5 no longer beats a long record. The screen says so.
- You're ranked from 5 games; under 10 you're "Provisional", listed below.
- Every rate has its games next to it ("58% · 40/70 wins").
- Your own row and page say "2 more games to be ranked".

**Fair "Best X"**
- "Best Mafia" needs 5 Mafia games and a win, and uses the same adjustment.
- Mafia 3 of 3 no longer beats 15 of 25.
- A profile's best role needs 5 games in that role.

**A fair MVP**
- Points for what each winning player did:
  - catches, saves, covers, good and bad shots;
  - votes for the player put out, judged from the voter's own side;
  - Mafia kills that landed, a Mayor's reveal, being alive.
- Ties go to fewer wrong votes, then who stayed longest; seat order only last.
- The end screen and History say why: "caught 2 Mafia (+6), 1 right vote (+2)".
- Old games are re-scored from their records.

**Also**
- "Your rank: #4 (up 2)" on the end screen of an online game that counts.
- After 30 s of waiting, the host can "Continue anyway". If everyone is in fact still connected, the app says so.
- Version 1.5.0+10. No new gate: 1.4.x phones play on.

## Test results
| Suite | Result |
|---|---|
| Engine, TypeScript | 128 passed. New: `coverage.test.ts` (C1–C5 and the shrinker's own test), `s22.test.ts` (9). The old 50-games test is retired (R11) |
| Engine, Dart | 25 passed. New: `coverage_test.dart` (C3, C4, the Doctor crash), `s22_test.dart`. **The same MVP as TypeScript on all 141 saved test games** (`fixtures/mvp.json`) |
| Server (vitest) | 134 passed. New: `sprint22.test.ts` (13), `load22.test.ts` (1) |
| App widget tests | 274 passed. New: `s22_stats_ui_test.dart` (7), including Arabic at 320×568 with text ×1.3 |
| `flutter analyze`, `dart analyze --fatal-infos`, `tsc` | clean |
| CI time | not measured yet: the first push measures it (Quin Q8) |

**What Part C found on its first run**
- **A crash in the phones' engine since 1.3.0.** A Doctor with nobody he may protect (next to a revealed Mayor, self-save off, "not twice" on) crashed the game on a phone hosting Wi-Fi or pass-and-play. The server was safe. Fixed, with a test that fails without the fix.
- **The proof (AC2).** Each old bug was put back, with the decks chosen for it taken out of the list:
  - Sprint 20's Doctor hang: caught by C2 (seed 1821) and C4.
  - Sprint 21's empty Mafia pick: caught by C4 only, at the smallest possible table.

  Quin repeated both in his own copies of the engine, with the same result.

**The load test (AC5).** One whole 8-phone online game, 4 days, in the Worker runtime:
- 62 messages from the phones and 8 connections.
- No wake-up of the room's own before the 12-hour close (there was no night timer).

Awake time (GB-s) can't be measured in the test runtime; Danial measures it after the release (AC4).

**Tried for real:** the Worker runtime (miniflare) for rooms, alarms, D1 rows read and the totals.
**Only against fakes:** the screens.

## [Ben · BA] acceptance review
| AC | Verdict | Evidence |
|---|---|---|
| S22-1 AC1: C in CI under 10 min, Dart has C3 and C4 | Accepted for Dart; **the CI time is measured on the first push** | `coverage.test.ts` (about 2.5 min locally plus the 90 s budget); `coverage_test.dart`; `nightly.yml` (25 min a night) |
| S22-1 AC2: the old bugs caught | Accepted | The proof above. C4's failures come out at 5 players by construction, which is smaller than the shrinker would reach; the shrinker's own test walks 18 players down to 7 |
| S22-1 AC3: old records replay | Accepted | `records-1.3.json` and every older fixture, both engines |
| S22-2 AC1: the rules as tests in both engines | Accepted after Q2, Q3, Q5, Q14 | `s22.test.ts`, `s22_test.dart`, `mvp.json`; the MVP checked at the end of every coverage game (winning side, never removed, none in a draw) |
| S22-2 AC2: the friends' cases | Accepted | sprint22 "the friends' cases"; `s22.test.ts`: a Citizen MVP by votes, a seat-order tie broken by points |
| S22-2 AC3: the quiet switch | Accepted | sprint22 "the first 1.5.0 build moves the titles quietly" |
| S22-2 AC4: old phones | Accepted (his Q4 ruling) | No crash; raw rates in the adjusted order until they update |
| S22-2 AC5: EN/AR on a small phone at large text | Accepted for the board, History and the plurals | The profile and the end screen at large Arabic text: the playtest |
| S22-4 AC1: rooms sleep | Accepted after Q1, Q6 | sprint22 "rooms sleep…" (a silent phone found by the next message), "[Quin Q1]", rooms "S1-2" |
| S22-4 AC2: the same rows with 1,000 games as with 10 | Accepted | sprint22 "the board reads the same number of rows…" (a real D1 count, not zero) |
| S22-4 AC3: totals match a full count | Accepted after Q7 | An independent count written in the test; titles and "Last 30 days" compared too |
| S22-4 AC4: real measurements | After the release | Danial |
| S22-4 AC5: load test | Accepted | `load22.test.ts` |
| S22-4 AC6: the migration only adds | Accepted | Two tables and an index, a rollback, and the runbook order in the rollback (Q12) |
| S22-5: 1.5.0+10 | Accepted | pubspec |

**Ben's own find:** R10 was decided on a wrong fact, and it was Ben's. The PRD said 1.4.x phones show the board's number as the win rate. Quin read the 1.4.x code: the rows show the phone's own raw rate, w ÷ g. Only the Best player title and Home's best line show the adjusted number. So on 1.4.x the board lists raw rates in the adjusted order: "C 80% 4/5" sits below "D 57% 40/70". Ben owns it. That's your question Q4 below.

## QA ↔ Dev (Quin: 17 findings, 1 block, 0 reached you)
| # | Finding | Dev's answer |
|---|---|---|
| Q1 **block** | A phone left connected for 12 h with no messages made the room wake itself in a loop | **Fixed.** With a phone still connected, the room looks again in 12 h, never in the past. Test, which fails on the old line |
| Q2 | In a Mafia win, votes were judged from the town's side | **Fixed** (Ben's call, under your T7): judged from the voter's side. Both engines; test |
| Q3 | Old games were re-scored without their votes | **Fixed.** A game from before 1.5.0 sends its record, and the phone replays it for the points. The History list shows the MVP line for 1.5.0 games only, so the two never disagree. Test |
| Q4 | 1.4.x phones show raw rates in the adjusted order | **His ruling: accepted** until they update (one order on every phone) |
| Q5 | The coverage tests never checked the MVP; parity on 4 games only | **Fixed.** Every finished coverage game's MVP is checked in both engines, and Dart names the same MVP on all 141 saved games |
| Q6 | The D1 test didn't make a phone go silent | **Fixed:** a silent phone mid-game, found by the next message, with no wake-up |
| Q7 | The D2 tests skipped titles and "Last 30 days", and compared the code with itself | **Fixed:** an independent count, titles and 30 days compared. The route adds only per-player reads (people, holders) |
| Q8 | CI time not shown under 10 min | CI's random budget cut to 90 s; a nightly workflow plays 25 min. **Measured on the first push** |
| Q9 | "Best Mafia" could go to a player with no wins | **Fixed:** at least one win |
| Q10 | No load test | **Added** (`load22.test.ts`, numbers above) |
| Q11 | Totals can drift: a rebuild racing a game end; two separate writes; first-build load; the nightly rebuild's CPU | Note. All of it heals at the 03:00 UTC rebuild. Danial's list |
| Q12 | Rolling back the tables before the Worker gives the board a 500 | Note: the order is written into the rollback |
| Q13 | Who voted for the player put out is now in every phone's end-of-game data | **His ruling: kept** (after the end only; nothing on screen beyond the MVP's own count) |
| Q14 | A Bodyguard covering a Mafia was rewarded; a Sniper whose bullet he took was punished | **Fixed:** covers count only for town players; a shot is judged by its aim (the engine keeps it). Both engines; test |
| Q15 | An old-app player's profile (no account) still reads every game | Note: they are few, and fixed in number |
| Q16 | C4 covers 5 players, two or three days, votes by "decide together"; C5 3 min, not 5 | Note. 6 players took 42 s per table even at two days; the votes' tally is covered by C2, C3 and C5. The nightly run gives C5 its long budget |
| Q17 | Arabic plurals without the dual; the last rank per phone; E-A2/E-A3 untested | **Fixed:** the dual and 3–10 forms, with a test; the last rank per account; E-A2 and E-A3 tests |

## Challenge log
- **The new tests → David:** the phone's Doctor crash, found on its first run.
- **David → David:** C4's first decks were chosen knowing the bugs. The proof was redone with those decks taken out.
- **Quin → David:** Q1 block, Q2, Q3, Q5–Q10, Q14, Q17 fixed with tests.
- **Quin → Ben:** Q4. R10 rested on a wrong fact about the 1.4.x screen; Ben owns it.
- **Quin → Ben:** Q2. Scoring the Mafia's votes from the town's side was wrong on paper. Ben ruled within T7.
- **Quin → Danial:** Q1 (the cost), Q11 and Q12 (drift, rollback order), Q13 (privacy).

## [Danial · Release] go / no-go
- **Migration 0016** only adds two tables and an index. It's safe before the new Worker is live: 1.4.x never reads them.
  - **Rollback:** the Worker first, then `rollbacks/0016_totals.sql` (Q12).
- **First build:** the first 1.5.0 board read builds the totals from every game and moves the titles quietly (T9). It reads every game once; at today's 88 games that's small.
- **Old phones:** 1.4.x keeps playing every mode; nothing is gated.
  - Their board shows raw rates in the adjusted order (Q4).
  - Their own end screen names the MVP by the old rule.
- **Cost:**
  - **Rooms:** they no longer wake every 30 s. The load test shows no wake-ups of the room's own in a game without a night timer.
  - **Board:** it reads a row per player instead of every game.
  - **Nightly rebuild:** it still reads every game once a night. On Free its CPU may run past 10 ms as games grow; it fails safely (the totals keep working). That's another reason for Paid at launch (R14).
- **After the release I measure for real (AC4):** the slowest requests' CPU (`wrangler tail`), GB-s per game, rows read per app start.
- **Checks:** git email is the noreply address. No secrets in the diff. Version 1.5.0+10. The gate stays at 100025.
- **Before go:** CI green on the exact commit, with its time measured (Q8). Q4 and Q13 are ruled.
- **Release notes (players):**
  - "A fairer leaderboard: a short lucky streak no longer beats a long record, and new players show as Provisional"
  - "Best Mafia and your best role now need 5 games"
  - "The player of the game is chosen by what they did, and the end screen says why"
  - "See your new rank after each game"

## Only a human playtest can show
- Whether the points MVP feels right at the table (T7), especially Mafia wins and Citizens winning by votes.
- Whether "Provisional", the adjusted % and "Everyone starts with 20 average games" make sense to the friends.
- A real silent drop on mobile data: whether "Continue anyway" at 30 s feels right, and whether the controls passing at the next tap is noticed.
- A room screen left on overnight on a charger, then the Durable Object's request count in Cloudflare (Q1, fixed).
- Arabic on a real small phone at the largest text: the MVP line on the end screen and the profile's "N more games".
- Whether "Your rank: #4 (up 2)" reads as the change from this game (it is the change since the last end screen you saw).
