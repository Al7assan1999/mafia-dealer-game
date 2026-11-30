# Sprint 23 report: 1.6.0, All gets every role, games that can't stall

Documents:
- PRD and rulings Q1–Q15: `docs/sprint-23-prd.md`.
- Decisions: `docs/decisions.md` (2026-11-29 and 2026-11-30).
- Built on Opus by the main session (the vote timer wakes the room).

## What a player gets
**All, with every role**
- 9–10 players: the Godfather and the Framer, the Doctor, the Detective, the Bodyguard, the Hunter, the Jester.
- 11–12: + the Silencer, the Mayor and Cupid. 13–16: + the Watcher and the Serial Killer. 17–20: the Sniper instead of the Hunter.
- The table can pick the Mafia count, as in Lovers. At 13 players with 4 Mafia every seat has a power.
- The mode picker says "Every role in play: no safe guesses".
- A Serial Killer and a town lover who are the last two now win together as the Lovers. A lover of the Serial Killer is told "the Serial Killer".
- A couple of two sides is told "If you two are the last alive, you win together".

**No more stalled votes**
- Online and over Wi-Fi, a "Vote timer" setting: off, 30, 60, 90 or 120 s. A new room starts at 60 s.
- Every phone counts down. When it runs out, whoever hasn't voted abstains and the vote is counted. Nobody can pause it.
- Pass-and-play has no vote timer (the table votes aloud on one phone).

**The last three**
- With Reveal roles on, the morning and day screens say "If nobody goes out today, the Mafia can win tonight" when that's true and the table could work it out anyway.

**A fix**
- The morning no longer says "the Mafia killed" when a lone death may have been the Sniper's or the Serial Killer's (Shadows, Lone Wolves, Lovers 17+, All). It said so since 1.3.0.

**Version** 1.6.0+11. A host on 1.6.0 deals the new All only when every phone is on 1.6.0 (`ROLES16_BUILD` 100027). A host on 1.5.0 or older still deals the old All, and older phones may join it.

## Test results
| Suite | Result |
|---|---|
| Engine, TypeScript | **140 passed**, typecheck clean. New: `s23.test.ts` (14). `records-1.5.json` keeps 1.5.0's 60 random games (byte-equal to the old `records.json`), replayed by both engines; `records.json` and `mvp.json` regenerated on purpose (only their All games changed: Quin checked that none of the 57 others did) |
| Engine, Dart | **32 passed**, analyzer clean. New: `s23_test.dart` (7): the 18 scripted 1.6.0 games replay byte-identical, the same views step by step |
| Server (vitest) | **140 passed**, typecheck clean. New: `sprint23.test.ts` (6) |
| App (Flutter) | **284 tests**: 283 passed in the full run; the one new test that failed there (its expectation was wrong: Reveal roles on narrows All at 9 to 3 Mafia) was fixed and passes in its file (10/10). Analyzer clean. New: `s23_ui_test.dart` (10); 6 older tests updated to the signed-off behaviour (the old All deck in 1.0.0 saved games, the new lover line) |

**What each layer proves:** the engine tests prove the rules and that both engines agree; the server tests prove the gate, the room waking for the vote timer, a late vote and a 1.5.0 phone in a timed room (against the test runtime); the widget tests prove the screens against fakes. **Not tried for real:** no emulator run and no real Cloudflare alarm this sprint. The vote timer has only run in the test runtime.

## QA ↔ Dev (Quin's 15 findings, then 1 gap and 2 notes from the re-check)
| # | Finding | Sev. | David's answer |
|---|---|---|---|
| Q1 | A 1.6.0 player in a 1.5.0 host's All lobby is shown the new deck; the server deals the old one | should-fix | **Fixed.** The room tells the lobby (`oldAll`, the deal's own rule); Wi-Fi falls back to the host phone's build. Tests: server E-B12/E-B13, Wi-Fi `info()`, lobby widget test |
| Q2 | P2's "you win together" is false for a Jester + town couple | should-fix | **Fixed** (Ben agrees, see the Challenge log): shown only to a couple of two sides |
| Q3 | The line leaked whether the Sniper had fired | should-fix | **Fixed**: any living Sniper stops it, both engines |
| Q4 | E-L2, L3, L5 untested | should-fix | **Fixed**: 'C2: what stops the line', both engines |
| Q5 | No widget test for a lone Sniper kill | should-fix | **Fixed**: Classic, Shadows, Lovers <17, All (old / new / unknown) |
| Q6 | E-B5, B6, B7 untested | should-fix | **Fixed**; E-B7 as written can't happen (Ben, below), its nearest case is tested |
| Q7 | A vote after the end counted until the room woke | note | **Fixed**: a late vote closes the vote first and doesn't count (server and Wi-Fi) |
| Q8 | Wi-Fi kept a refused vote timer | note | **Fixed** |
| Q9 | A 1.5.0 host has a 60 s timer he can't see; any setting change turns it off | note | **Deferred** (Ben agrees): it goes away as hosts update; on the playtest list |
| Q10 | A 1.5.0 host taking over a lobby a 1.6.0 phone set up gets "old app" | note | **Deferred**: the Sprint 21 Q6 rule (the build that sent the setup decides); any setting change clears it |
| Q11 | An older install reconnecting mid-game reads a Serial Killer lover as "town" | note | **Deferred**: the same rare risk as 1.4.0 |
| Q12 | `ROLES16_BUILD` assumes release run #27 | note | **Danial** checks the run number before releasing |
| Q13 | The line could tell whether a couple exists | note | **Fixed**: Cupid in the deck and no broken heart yet: no line |
| Q14 | No proof an old phone replays a timed-out vote | note | **Fixed**: a Classic rv 2 game in the fixtures; Quin replayed it on the 1.5.0 engine |
| Q15 | The new All at 9–12 said "this player died" with only the Mafia killing | nit | **Fixed** |
| gap | No lobby test of the old deck | — | **Fixed** (the widget test above) |
| N1 | The line almost never shows in Lovers or All 11+ (Cupid is always there) | note | Accepted: it's the price of Q13. For Alhassan, below |
| N2 | Deploy the server before the app | note | Danial |

Findings raised: 18. Reached the user before QA caught them: **0**.

## [Ben · BA] Acceptance review
| AC | Verdict | Evidence |
|---|---|---|
| S23-1 AC1 the deck | Accepted | `s23.test.ts` 'B1…' (every n 9–20, every Mafia count); Dart 'B1…' |
| S23-1 AC2 setup, lobby, Wi-Fi | Accepted, with a caveat | lobby widget test (old/new deck), Wi-Fi `old_app`; **no screenshots of the setup screen with the new All were taken** (no screens test exists in this repo any more): on the playtest list |
| S23-1 AC3 gate, old host, old records | Accepted | `sprint23.test.ts` E-B12/E-B13; `s23_ui` Wi-Fi; `records-1.5.json` in both engines |
| S23-2 AC1 E-B1–B11 | Accepted | `s23.test.ts` by name; Dart replays all 18 games |
| S23-2 AC2 role pairs | Accepted | `coverage.test.ts` C1–C4 now deal the new All (Serial Killer with Cupid) |
| S23-2 AC3 old records | Accepted | record tests; 0 old games changed |
| S23-3 AC1 E-B14 | Accepted | `s23_ui` 'E-B14 online' (6 modes), 'E-B14 pass-and-play' |
| S23-3 AC2 P1, P2 EN/AR | Accepted | `s23_ui` lover tests and the Arabic small-phone test |
| S23-4 AC1–AC3 vote timer | Accepted | `s23.test.ts` C1, Q14; `sprint23.test.ts` (4); `s23_ui` Wi-Fi |
| S23-4 AC4 setting and countdown | Accepted | `s23_ui` 'C1 online', 'the Vote timer is a setting…', Arabic test |
| S23-4 AC5 the line | Accepted | `s23.test.ts` 'C2…' (both), Dart mirror, `s23_ui` C2 tests |
| S23-5 release | Pending Danial | version 1.6.0+11 |

**Ben's own find (neither Dev nor QA raised it):** the setup marks **All as "Suggested" for every table of 9 or more** (`suggestedMode`, `app/lib/core/ui.dart`). Until now that meant three extra roles. Now it steers every new group of 9+ into the most crowded deck there is, with no plain Citizen at 13. **Question for Alhassan (Q16):** keep All as the suggestion from 9, or suggest Lovers (or Classic) and leave All for groups who ask for it? Ben suggests **Lovers from 9 and All from 13**, decided after a playtest. Not changed in this build.

## Challenge log
| Who | Challenged | About | How it ended |
|---|---|---|---|
| Quin | David | Q1: the lobby showed the new All in an old host's room | Fixed, with tests on the server, Wi-Fi and the lobby |
| Quin | Ben | Q2: P2's line promised the Jester a win he doesn't get | **Ben owns it**: he proposed "for every lover" without checking E-B5, his own case. The line now shows only to a couple of two sides |
| Quin | David | Q3, Q13: the line leaked the Sniper's bullet and the couple | Fixed in both engines; N1 is the cost |
| Quin | David | Q4–Q6, Q14: ACs without their tests | Fixed |
| Quin | David | Q7: a late vote counted | Fixed |
| Ben | Ben | E-B7: the PRD's "nobody left to shoot" can't happen in All | **Ben owns it**: two kills a night and the Serial Killer's two-player win make it unreachable; the nearest case is tested |
| Ben | Ben | E-B16: "only the MVP could differ" on a 1.5.0 phone | **Ben owns it**: a 1.5.0 phone refuses an rv 4 game outright; History shows it without an MVP until the phone updates |
| David | Quin | Q9–Q11 | Deferred in writing; Quin accepted |
| Ben | — | Q16: All as the Suggested mode from 9 | For Alhassan |

## For Alhassan
- **N1:** the "Mafia can win tonight" line will mostly show in modes without Cupid. In Lovers and All 11+ it needs a broken heart first, or it would hint whether a couple is alive.
- **Q16** above.
- **Release notes (for players):** "All now deals every role: the Framer, the Silencer, Cupid, the Serial Killer and more; a vote timer so no vote waits forever (60 s by default; the host can change it or turn it off in the room's Rules); when the Mafia can win tonight, the day says so; the morning no longer blames the Mafia for a death that may not be theirs."

## What only a playtest can show
- Whether 60 s is long enough for a table that talks during the vote, and whether a silent cut at 0 annoys people.
- The 13-player, 4-Mafia full table: fair or crushing for the town?
- A mixed-version All lobby during the rollout (1.5.0 host, 1.6.0 guests), and a 1.5.0 host's invisible timer (Q9).
- The Arabic screens on a real small phone: the setup with the new All, the vote clock, the red line on the morning.
- Whether the "Mafia can win tonight" line changes how the last three play.

## [Danial · Release] Go / no-go
- CI: not run yet (nothing pushed). **Go only after CI is green on the commit to release.**
- Version 1.6.0+11 rises; the gate assumes build **100027 = release run #27** (the last was #26). If any other release run happens first, `ROLES16_BUILD` (protocol) and `roles16Build` (app) change before this release (Q12).
- `git config user.email` is the noreply address. No secrets in the diff (scanned: no keys, google-services, keystore, `.env`).
- No D1 migration.
- Cloudflare: one room wake-up per timed vote (3–6 per game), the same kind as the night timer: a handful of Durable Object requests per game, far inside the free tier. No new D1 writes.
- Old phones: 1.4.x and 1.5.0 play everything except a 1.6.0 host's All; a 1.5.0 host's All still deals the old deck. Old phones ignore `oldAll`, `voteT` and `mafiaTonight`; a timed vote reaches them as a normal result.
- **Order (N2):** CI deploys the Worker on main before the release workflow builds the app, so the server is live first. Keep that order.
- **Verdict: go**, once CI is green and the run number is #27. Commits: engine / server / app / docs, as usual (`records-1.5.json` and the fixtures go with the engine).
