# Sprint 29 report: Player Stats revamp, the ladder carousel, hexagon emblems, my position (1.7.6+16)

PRD: `docs/sprint-29-prd.md` (signed off 2026-12-13, "Sign off as is"). App + one additive server field (`me.pos`); no
D1 migration.

## 1. Test results (local, the uncommitted tree)
- App: `flutter analyze` no issues; `flutter test` **341 passed, 0 failed** (`test/s29_test.dart`: 9); click map 25 passed.
- Server: `npm run check` clean; `npm test` **173 passed** in 21 files (`server/test/sprint29.test.ts`: 3).
- Emblems for review: `docs/qa/s29/emblems.png` (made by `app/tool/emblems_test.dart`, not a CI assertion).
- CI has not run on it yet (nothing is committed).

## 2. QA ↔ Dev (Quin raised 18: 1 BLOCK, 2 MAJOR, 8 MINOR, 7 NIT; none had reached Alhassan)
| # | Finding | Answer (main session, after David's build) |
|---|---|---|
| Q1 BLOCK | The ladder, filters and tabs were a fixed header: the board had 2 rows at 360×640 text 1.3, **none** at 320×568 text 2 (and overflowed) | **Fixed:** Stats is one scroll: the ladder and the filters scroll away, the tabs stay pinned under the app bar, the "You" row stays at the bottom. Test: `[Quin Q1] the ladder and filters scroll away and the tabs stay…` (360×640 ×1.3 and 320×568 ×2, Arabic: no overflow, ≥4 / ≥2 whole rows). |
| Q2 MAJOR | The 100-row board repainted every row on every scroll frame; the highlight rebuilt all rows | **Fixed:** the board is its own layer (`RepaintBoundary`), and only my row listens to the highlight (`ValueNotifier`). |
| Q3 MAJOR | Smoothness (no frame over 16 ms) not measured: no phone or emulator attached | **Open, not a block:** the code side is sound by Quin's reading (cards painted once, only the transform and opacity change). Only a profile build on a real phone can show the frame chart: it's on the playtest list (§4). Cheaper fallbacks are ready if it stutters (a scrim instead of opacity, no blur in neon). |
| Q4 MINOR | Exact ties: "#2" pinned vs "3" on my row; a tie at 100th made the tap do nothing | **Fixed:** the board's order has a third key (the player id), the server takes my place from the rows when I'm on them, and the app shows my row's own number. Test: `[Quin Q4] an exact tie…` (on the board and past 100). |
| Q5 MINOR | The count read every row ahead of me, each time | **Fixed:** no count when I'm on the rows; the count starts from `rating >= mine` (the board index's range). Estimate below (§6). |
| Q6 MINOR | TalkBack read the pinned row without its tier | **Fixed:** an emblem says its tier's name (left out where the name is written beside it). |
| Q7 MINOR | The tier badge overflowed at 320 wide, text 2 | **Fixed:** the name ellipsizes. |
| Q8 MINOR | An old failed request's error showed over newer data | **Fixed:** only the latest request may show an error, and success clears it. |
| Q9 MINOR | An unknown tier said "Top tier" | **Fixed:** no progress line for a tier this build doesn't know. |
| Q10 MINOR | A blank 190 dp space when the first load failed | **Fixed:** the ladder shows on Silver, without a rating, until the answer comes. |
| Q11 MINOR | Tests proved less than their names | **Fixed:** "my row on screen" now means between the pinned tabs and the "You" row, and the highlight is checked; the Q1 sizes are tested. **Deferred (Ben agrees):** a golden for the emblems (fonts and rendering differ between Windows and CI), a test for the old-server fallback. |
| Q12 NIT | A mode never played shows the start rating on the ladder | **Not a bug (Ben):** the ladder shows the rating of the board you're looking at. |
| Q13 NIT | The medal opens a second ladder over the first | **Kept:** once the ladder scrolls away, the medal is how to see it again. |
| Q14 NIT | "N more games" twice | **Kept:** one in the list, one pinned; harmless. |
| Q15 NIT | No retry for the roles | **Fixed:** pull to refresh reloads them too. |
| Q16 NIT | A long drag moves 2–3 tiers | **Not a bug:** a page is 0.42 of the width; a flick moves one. |
| Q17 NIT | Thin wings at 18–20 dp | **Accepted (Ben):** colour and the chevrons tell them apart at that size; full detail on the ladder. |
| Q18 NIT | A reload re-centred the ladder out of a finger's drag | **Fixed:** it waits while the ladder is moving. |

## 3. [Ben · BA] acceptance review
| AC | Verdict | Evidence |
|---|---|---|
| AC1 filter bar | Accepted | `AC1 each control sends its query and keeps the others…` |
| AC2 tabs, pinned "You" | Accepted | `AC2 tabs switch by tap and by swipe; my 60th row…`, `[Quin Q1]…`, server `sprint29.test.ts` ×3 |
| AC3 ladder carousel | Accepted, **except smoothness**, which waits for the phone check | `AC3` ×4 (centred on bronze/gold/master with "N points to…", a fling snaps one tier, Arabic right to left, a profile's card) |
| AC4 emblems | Accepted | `AC4` ×2 (16/32/96 dp, noir and neon), `docs/qa/s29/emblems.png` |

**Ben's own find (nobody raised it):** the filters sit above **both** tabs, but **Best by role ignores them** (it's
always all time, everyone). A player who picks Friends and opens Best by role sees nothing change. Proposal for later:
a line "All time · everyone" on that tab, or the filters hidden there.

## 4. For Alhassan's playtest (only real phones can show these)
- **Smoothness (Quin Q3):** fling the ladder left and right, in noir and in neon; scroll the board; tap "You". Any
  stutter: tell us, the cheaper drawing is ready.
- A small phone with a large system font, in Arabic: the board should get the screen once you scroll.
- TalkBack: the tabs, the Mode menu, the "You" row (it should say the tier).
- The emblems at small size in the board rows; the neon glow.

## 5. Challenge log
- Quin → David: Q1 BLOCK (the header left no board on small phones); David's AC1 test only checked for overflow. Fixed
  with a test at the sizes that failed.
- Quin → David: Q2, the board change David chose (a column, to make "jump to me" exact) cost a repaint per frame. Kept
  the column, fixed the cost.
- Quin → Ben: Q3, AC3 can't be accepted without a frame chart. Ben accepts the rest of AC3 and leaves smoothness open
  for the phone.
- Ben → everyone: Best by role ignores the filters above it (§3), not raised by Dev or QA.

## 6. [Danial · Release] go / no-go
- [x] Version rises: `1.7.5+15` → **`1.7.6+16`**; the build number comes from the CI run.
- [x] `git config user.email` is the GitHub noreply address.
- [x] Nothing secret in the diff.
- [x] No D1 migration. The server change only adds `me.pos` and a tie-break to the board's order.
- [x] D1 cost: no extra query for a player in the top 100; below that, one count over the players ahead (about 3 rows read
  each). With today's players (a few dozen) that's well under 1,000 reads per load, far inside the free tier's 5 M a
  day; at 1,000 ranked players, a player at the bottom costs about 3,000 per load: worth watching, not a problem now.
- [x] Old builds: unaffected (an added field). A new app on the old server falls back to its row's number.
- [ ] CI green on the exact commit: after the commit (the server deploys with it).
- [ ] Smoothness on a real phone (Q3): before the release goes to the closed track.

**Release notes (for players):** Player Stats, redesigned: the rank ladder slides sideways, centred on your rank, with
the points to the next one; New rank emblems; Simpler filters, and tabs for the leaderboard and the best by role; Your
place on the board, pinned at the bottom: tap it to jump to your row.

**Danial: go** for the commit; **release after** the smoothness check on your phone. Stopped here: commit, push and
release wait for Alhassan's word.
