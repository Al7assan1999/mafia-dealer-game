# Sprint 27 report: the online lag fix (server only)

PRD: `docs/sprint-27-prd.md`, signed off 2026-12-09. Built in the main session (room and hub timing). Ben and Danial
ran in the main session on Opus 5.5, and Quin ran on Opus 5.5. No app build, no D1 migration. The Worker deploys from
CI on `main`.

## What changed
- **[David · Dev] The room tells players first** (`server/src/room.ts` `commit()`). The order is now: save the room, set
  the alarm, broadcast, and only then write to D1. The 946 ms (median) wait when a timer ran out was these D1 round
  trips, made before anyone was told.
- **Presence has its own line.** The room's status and each member's presence go on an ordered line, values taken when
  queued (`later()`, `presenceOf()`). A move never waits for them. A D1 error now costs presence, never the game:
  before, one failed presence write stopped the room from telling anyone about the move.
- **The end of a game shows at once.** The end screen goes out with `gameId: null`. Then the game, its rating and the
  titles are written on the main line, and a second `room` message carries the `gameId`. Because it stays on the main
  line, "Play again", "Back to the lobby" and valid / invalid wait for the save. If the save failed, the host's
  "Play again" and "Back to the lobby" try it again, and are refused until it works (Q1).
- **Joining.** A phone coming back after a drop gets its socket with no D1 write before it. A phone entering a room
  writes its room code first, so "Invite from Home" always passes (Q4).
- **The hub hands back its socket at once** (`server/src/hub.ts`). The bell count, then online, follow on the hub's
  line. Online is decided when the write runs, so a quick open-then-close ends offline. `setOnline` writes, and tells
  friends, only on a real change.
- **A room's late write never touches a player now in another room** (`setRoom`: "in" needs no room or this one, and
  "out" needs this one) (Q3, R2).
- **A timing line per room change** (AC7): `{ t: 'room_timing', room, why, toBroadcastMs, afterMs }`. Only the room
  code is logged, never player data.

## Evidence
- Server: **166/166** (153 existing, 12 new in `server/test/sprint27.test.ts`, 1 more existing test changed). Engine:
  146/146. The app didn't change.
- **Proved red before green.** Against the pre-sprint `room.ts` / `hub.ts`, 5 of the first 8 tests fail: AC1 (the room
  stops telling anyone when presence writes fail), AC4 (joins with presence failing), AC3 end-first, AC3 save-fails-once,
  and AC7. Against David's first build, Q1's test fails. R2's test fails on the old `setRoom` (it overwrites
  unconditionally).
- **Guards only** (they pass before and after): AC2 burst order, AC3 "Back to the lobby", AC5 hub open-and-close, and
  the Q2, Q3 and Q4 tests. A fast local D1 can't make those races happen; the tests check the outcome.
- Three existing tests now wait for `room.gameId` after the end: `rooms.test.ts` S1-6, and `sprint24.test.ts` 107 and
  130. Two presence checks now poll: `rooms.test.ts` 126 and 208.

## QA ↔ Dev notes
**[Quin · QA]**, first pass: 11 findings (1 block, 5 should-fix, 5 notes). Re-check: block lifted, and 4 new small
items (R1–R4). Second re-check: R1 and R2 hold, plus 1 note (N1). **16 findings in all; none reached the user first.**

| # | Finding | David's answer | Quin's re-check |
|---|---|---|---|
| Q1 block | A failed save, then "Play again" or "Back to the lobby", loses the game for good | Fixed: the save is tried first, `err('server')` until it works. Test | Holds, block lifted |
| Q2 | `Promise.all` lets the next presence job start early | Fixed: `allSettled`. Guard test | Holds |
| Q3 | Room A's clear-out wipes room B's presence | Fixed: clear only from this room. Guard test | Holds; residual case R2 |
| Q4 | "Invite from Home" races the presence line | Fixed: an entering phone writes its code before the socket. Guard test | Holds; cost R3 |
| Q5 | Order tests don't build a backlog; 2 older tests passed by luck | Fixed in part: the 2 tests poll. A backlog can't be built locally | Partly closed |
| Q6 | `ctx.waitUntil` does nothing in a Durable Object | Fixed: removed, comments and AC6 rewritten (Ben agreed) | Holds |
| Q7 | A join with D1 down fails on the blocks | Fixed: falls back to the room's saved blocks. The other two parts: not a bug (rare / needs the row) | Holds |
| Q8 | A reset between the batch and the save rates a game twice (pre-existing) | Fixed: save right after the batch | Holds |
| Q9 | The hub's "first socket" guess | Fixed: every connect checks (conditional write) | Holds |
| Q10 | `unread` late and overwriting | Fixed: sent first, as before | Holds |
| Q11 | Log gaps (close, a throwing commit, Worker auth) | Deferred, Ben agreed | Accepted |
| R1 | `allSettled` hides presence errors | Fixed: rejected writes are logged | Holds |
| R2 | Room A's "in A" can still overwrite room B | Fixed: "in" needs no room or this one. Test | Holds |
| R3 | Q4 adds one D1 write per entering phone | Accepted, written into AC4 and AC8 (Ben agreed) | Accepted |
| R4 | The refusal reads as a generic error; a refused `deal` leaves the `gameId` unannounced | Deferred, Ben agreed: rare (only after a failed save), and the next change sends it | Accepted |
| N1 | After R2, a stale room code stays until the next join, when `join()`'s direct write fails or `x-user` lags the row | Accepted under E4 (Ben agreed): needs a D1 failure or a race of a few ms | Note |

## [Ben · BA] acceptance review
| AC | Verdict | Evidence |
|---|---|---|
| AC1 told first | Accepted | "with every presence write failing, a game is dealt and played to the end on every phone" (red before) |
| AC2 presence line | Accepted | burst test, Q2, Q3, R2 tests; backlog order by design, not testable locally |
| AC3 end first | Accepted | "the end goes out without a gameId…", "Back to the lobby…", "saving fails once…", Q1 test |
| AC4 socket at once | Accepted, as changed (R3) | "a new phone joins and a dropped one rejoins" (red before); Q4 test |
| AC5 hub | Accepted | AC5 test |
| AC6 work finishes | Accepted, as changed (Q6) | AC2, AC4 and AC5 end states; eviction accepted as E9 |
| AC7 timing line | Accepted | formatter test; production read by Danial after release |
| AC8 nothing else moves | Accepted | full suites green; no protocol change; writes counted in the PRD |

**Ben's own find:** when a message wakes the room and finds silent sockets, `webSocketMessage` commits twice (the
sweep, then the message), and AC7 writes two lines labeled `message`. Those messages are counted twice. It's minor, and
Danial reads the numbers knowing it. Not fixed.

## Challenge log
- **[Ben] → [David]**, at the PRD: moving the save after the broadcast would let the end screen fetch rating points
  that don't exist yet. Ended in AC3's second `room` message: the app reads the rating only once `gameId` is set.
- **[Quin] → [David]**: Q1 (block) through Q11, then R1–R4. All answered in writing (table above).
- **[Quin] → [Ben]**: the PRD's AC3 claimed the host's buttons wait for the `gameId`. Only valid / invalid do. Ben owns
  the mistake: corrected in the PRD, and fixed by Q1.
- **[Quin] → [Ben]**: AC6 promised something Cloudflare doesn't do (`waitUntil` in a Durable Object). Ben rewrote AC6.
- **[Ben] → [David]**, at acceptance: the double timing line on a sweep (above). Left as it is, noted.

## Tried for real vs against fakes
- **All tests run on the local Workers runtime (Miniflare) with a local D1.** That proves the order of messages and
  writes. It can't show real D1 round trips from Europe, eviction, or a deploy in the middle of the line.
- CI's emulator job runs the real app against `wrangler dev` with this Worker, so an older-style app is tried against
  the new server there.
- **For the human playtest** (two or more phones, the real network):
  - Does a timer running out (night, vote, the Hunter's aim) feel faster?
  - How long do the rating row and valid / invalid take after the end screen, and is "Play again" in that gap fine?
  - Leave a room and quickly join a friend's room, then invite someone from it.
  - Airplane mode on and off with the app open: does the friend's online dot settle, and does the bell badge stay right?
- **After release, Danial reads `room_timing` in Workers Logs:** `toBroadcastMs` by `why`, compared with the 946 ms
  timer median from before.

## [Danial · Release] go / no-go
**Go, once the commit is green in CI.** Checked:
- **CI:** not run yet. Nothing is committed, and CI runs on the commit pushed to `main`. Locally: server 166/166, engine
  146/146. The CI job on `main` applies migrations (none new), then deploys the Worker.
- **Version / build:** no app build, so the build number stays at 100032. Server only.
- **Git identity:** `git config user.email` is the GitHub noreply address.
- **Secrets:** none in the diff (no keys, `google-services.json`, keystore, `key.properties` or `.env`).
- **D1 migration:** none.
- **Cloudflare cost and limits:**
  - Durable Object requests: unchanged.
  - D1 writes: equal or fewer per game. The exceptions are one write per phone entering a room (R3) and one conditional
    `online` check per extra phone connecting to the hub. A few hundred a day against the free tier's 100,000.
  - Workers Logs: about one `room_timing` event per room change, at most the Durable Object request count (5,000–8,500 a
    day), so about 10,000 a day at most. The free tier allows 200,000.
- **Older app builds:** same protocol. They get one extra `room` message at the end, which they already handle. The
  `unread` count now comes just after the socket opens. Quin checked both against the app.
- **Release notes:** none needed (no app release). If you want one line: "Online games respond faster when a timer runs
  out or a game ends."
- **After the deploy:** read `room_timing` in Workers Logs for a few days, `toBroadcastMs` by `why`, against the
  946 ms timer median from before.
