# Sprint 28 report: voice pause / speed / drag, toasts on top, one room for many invites, the Home Continue card (1.7.5+15)

PRD: `docs/sprint-28-prd.md` (signed off 2026-12-13, "Sign off as is"). App only: no server, no D1, no new strings.

## 1. Test results (local, the uncommitted tree)
- `flutter analyze`: no issues.
- `flutter test`: **332 passed, 0 failed** (18 in `test/s28_test.dart`: 13 by David, 5 added after Quin's review).
- `flutter test tool/click_map_test.dart`: 25 passed.
- CI has not run on it yet (nothing is committed).

**Home, scroll overflow at text 1× (px), before → after:**

| Phone | Home shows | Before | After |
|---|---|---|---|
| 360×640 | nothing extra | 49 | 0 |
| 360×640 | the guide offer / Resume / Back to Wi-Fi (one) | 155 / 156 / – | 0 |
| 360×640 | Resume + Back to Wi-Fi | 219 | 37 |
| 360×640 | everything | 325 | 143 |
| 393×851 | everything | 114 | 0 |
| 360×640, text 1.3× | nothing extra | – | 92 |
| 360×640, text 1.3× | everything | – | 418 (en) / 426 (ar) |

The PRD's targets are met; the cases beyond them still scroll, by the amounts above.

## 2. QA ↔ Dev (Quin raised 18: 0 BLOCK, 4 MAJOR, 5 MINOR, 9 NIT; none had reached Alhassan)
| # | Finding | Answer (main session, after David's build) |
|---|---|---|
| Q1 MAJOR | Closing the friends drawer while the room is being made popped **Home** (black screen after leaving the room); an error then was lost | **Fixed.** The drawer is removed by its own route (`removeRoute`), never `pop`; if a room opened meanwhile (the banner's Join) the new one isn't pushed over it; an error with the drawer gone still shows (`toastNav`). Tests: `[Quin] Q1 … the room opens over Home`, `… a failing create still says so`. |
| Q2 MAJOR | The minimized room's toasts landed on the top bar (measured while the room bar was leaving) | **Fixed** with Q3/Q8: the toast measures the screen **on top** (a route observer), and re-measures every 100 ms while it's up (2.5 s), so it follows the room bar going. Test: `Q8 … Q2 toastNav on Home is below it too`. |
| Q3 MAJOR | Screens with tabs under the app bar (Friends, History): the toast covered the tabs | **Fixed:** the top is `ScaffoldState.appBarMaxHeight` (status bar and tabs included). Test: `Q3 a screen with tabs…`. |
| Q4 MAJOR | Dragging one voice slider moved every voice message | **Fixed:** the drag is kept with its message id. Test: `Q4 dragging one voice slider moves only that message`. |
| Q5 MINOR | Recording reset a paused message to 0:00 (`stop()`) | **Fixed:** recording pauses instead. Real phone only (no mic in tests). |
| Q6 MINOR | Compact Home header overflowed at text 2× | **Fixed:** the name ellipsizes. |
| Q7 MINOR | TalkBack no longer read toasts | **Fixed:** `Semantics(liveRegion)`. |
| Q8 MINOR | A toast kept its first place after Back | **Fixed** (see Q2). |
| Q9 MINOR | Test gaps | **Partly fixed:** tests for Q1–Q4, Q8, and AC5 now checks the three exact ids. **Deferred (Ben agrees):** keyboard-open screenshots, an Arabic slider test, `backToRoom` hidden while minimized, the update card collapsing the logo, the real player's call order: these go to the human playtest list below. |
| Q10 NIT | A saved 1.5× started at 1× for a moment | **Fixed:** the speed is set before it plays. |
| Q11 NIT | Pause during the fetch left a 0:00 and a speed chip on a never-played message | **Fixed.** |
| Q12 NIT | Small speed chip; slider without a spoken value | **Fixed:** a ~40 dp target; the slider reads its time. |
| Q13 NIT | 236 px row overflowed a 320 dp phone | **Fixed:** at most 236. |
| Q14 NIT | Toast vs banner frames; banner arriving after the toast | **Fixed** by the re-measure (the banner's bottom is turned into the overlay's frame). |
| Q15 NIT | Cleanup | **Fixed:** the overlay entry is disposed, the pause awaited, the test hooks `@visibleForTesting`. **Not a bug:** `messengerKey` stays wired (harmless). |
| Q16 NIT | A paused message shows its place, the PRD said its length | **Not a bug:** Ben accepts it (better: you see where you stopped). |
| Q17 NIT | David's 3 s wait in `account_test` | **Not a bug:** a tap on the toast's own box puts it away, as the PRD says. |
| Q18 NIT | A late "ended" event from the old clip could stop the new one | **Deferred (Ben agrees):** a window of milliseconds, real phone only; every cheap guard risked a message stuck "playing". Revisit if a tester sees it. |

One regression from the fixes, caught by the suite before this report: a message still sending (no id) matched an empty drag (`s26_ui_test`). Fixed the same hour.

## 3. [Ben · BA] acceptance review
| AC | Verdict | Evidence |
|---|---|---|
| AC1 pause / resume | Accepted | `AC1 pause at a place and resume from it…` (state logic against the test seam) |
| AC2 speed, remembered (Q1) | Accepted | `AC2 the chip cycles…` (reloads Prefs) |
| AC3 drag | Accepted | `AC3 a drag to the middle…`, `Q4 …` |
| AC4 toasts on top | Accepted, with the keyboard screenshots moved to the playtest | `AC4 (en/ar) on Home…`, `AC4 on a screen with an app bar`, `AC4 in a room`, `AC4 with the invite banner up…`, `Q3`, `Q8` |
| AC5 one room | Accepted | `AC5 three taps…`, `AC5 the one room opens with every friend…` (exact ids), `AC5 a room opened with three…`, `[Quin] Q1 …` ×2 |
| AC6 Continue card | Accepted | `AC6 Home fits without scrolling…`, `AC6 the card…`; the table in §1 |

**Ben's own find (nobody raised it):** after an invite from Home, opening the drawer again **inside the new room** shows those friends with "Invite" again, not "Invited" (that drawer is new and doesn't know), so a second tap sends a second push. Minor; logged as a proposal for later, not fixed in this sprint.

## 4. For Alhassan's playtest (only real phones can show these)
- **Voice:** pause / resume / 2× sound right on Android; drag the slider with a finger, in Arabic (right to left); record a reply while a message is paused, then play it on (it should continue, not restart); screen locked mid-play.
- **Toasts:** notch and gesture-bar phones; with the room bar up; with the keyboard open (it should no longer hide them); the invite banner and a toast together; TalkBack.
- **Invites:** from Home, tap Invite on three online friends quickly: one room, three pushes (app open and closed on their side). Tap Invite, then Back before the room opens: the room opens over Home.
- **Home:** a small phone with an offline game to resume and a Wi-Fi room to go back to, English and Arabic, noir and neon, system font enlarged.

## 5. Challenge log
- Quin → David: Q1–Q4 MAJOR, not caught by any of David's 13 tests; all four fixed with tests.
- Quin → David: "the 3 s wait hides a bug" (raised in the brief) → Quin himself cleared it (Q17).
- Quin → Ben: AC1 wording (Q16) → Ben accepts the build's behaviour.
- Ben → Dev: Q18 deferral challenged as "a known bug shipped" → kept deferred: the guard's own risk (a stuck player) is worse than the race.
- Ben → everyone: the drawer-in-the-room "Invite" again (§3), not raised by Dev or QA.

## 6. [Danial · Release] go / no-go
- [x] Version rises: `1.7.4+14` → **`1.7.5+15`** (`app/pubspec.yaml`); the build number comes from the CI run.
- [x] `git config user.email` is the GitHub noreply address.
- [x] Nothing secret in the diff (no keys, `google-services.json`, keystore, `key.properties`, `.env`).
- [x] No D1 migration; no server change. Cloudflare cost: none added (toasts, voice and Home are on the phone; invites are the same calls as before, fewer rooms made).
- [x] Old builds: unaffected (app only; the server sees the same requests).
- [ ] CI green on the exact commit: after the commit.

**Release notes (for players):** Voice messages: pause, carry on where you stopped, play at 1.5× or 2×, and drag to any point; Messages now show at the top of the screen, and a swipe puts them away; Inviting several friends from Home opens one room with all of them invited; Home is tidier: anything to continue is in one card, and Home fits small phones.

**Danial: go**, once CI is green on the commit. Stopped here: commit, push and release wait for Alhassan's word.
