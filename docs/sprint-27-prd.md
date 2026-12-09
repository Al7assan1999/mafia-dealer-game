# Sprint 27 PRD: the online lag fix (players are told first, the database is written after)

**[Ben · BA]** Input: his request of 2026-12-09, from the lag investigation (handoff 2026-12-09, measured the same day).
**Build in the main session:** it touches room and hub timing and concurrency (the sprint rule).
Server only: no app build, no D1 migration, no screen changes.

## 1. What players feel, and why (measured, last 7 days, Cloudflare Workers Logs; the logs are sampled)
| Where | Median | p90 |
|---|---|---|
| Room: a game message (vote, night choice, chat) | 19 ms | 95 ms |
| Room: a timer runs out (night, vote, the Hunter's aim) | **946 ms** | **2.3 s** |
| Room: a phone joins or comes back after a drop | 256 ms | 584 ms |
| Hub: the app opens its live socket | 261 ms | 546 ms |
| D1: one query, inside the database | 0.2 ms | 0.4 ms |

- D1 isn't slow. Every query is a round trip to the database in Eastern Europe (EEUR), and the room makes them
  **before** it tells the players anything.
- `commit()` (`server/src/room.ts`) saves the room, then waits for D1, and only then broadcasts. When the phase or the
  player count changes, the D1 work is: the room's status, then every member's presence (their `users` row, their
  friends, a message to each friend's hub). When a game ends, it also includes saving the game, its rating and the titles.
  All of it runs in the room's one-at-a-time queue, so the next player's tap waits too.
- When a phone joins, it gets its socket only after that same work. So do the two duplicate `setRoom` calls in
  `join()`.
- The hub hands the app its socket only after marking it online (one D1 write, two reads, a message to every online
  friend's hub) and counting the unread bell (three reads).
- Ordinary moves are already fast on the server (19 ms). The rest of what players feel on them is the network: most
  play from Syria through Milan and London. That is for the connection test (proposal P2), not this sprint.

**Ben's own find (nobody raised it):** because the broadcast comes last, **a D1 error freezes the room**. If a presence
write fails, `commit()` throws before `broadcast()`. The move is saved, but no phone hears about it until the next
change. After this sprint a D1 error costs presence, never the game.

**Old app:** `docs/old-app-parity.md` has nothing on speed or the relay. The old app's rooms didn't record games or
presence online, so there is nothing to match there.

**[Brad · Market]** not asked: no screen changes, and nothing a player sees changes except speed.

## 2. Acceptance criteria
**AC1: the room tells players first.** In `commit()`, the order becomes: save the room (Durable Object storage), set the
alarm, **broadcast**, then the D1 work.
- *Test:* a D1 trigger makes every `UPDATE users` fail. A game is dealt and played to the end. Every phone still gets
  each `events` / `room` / `view` message for every step. Today the first phase change freezes it.

**AC2: presence never holds a move.** The room's status (`rooms.status`) and each member's presence (`setRoom`) go on
their own one-at-a-time line, kept in the order they were made. Each one carries its final values, so the last write
always wins. The next player's tap doesn't wait for them. Closing a room clears presence on the same line, after
anything already waiting. `join()` calls `setRoom` once (today it's twice).
- *Test:* presence after a burst (join, join, deal, leave, close) ends right, both in `users` and in what friends' hubs
  received. The last message wins; none comes in an older order.

**AC3: a game's end is shown at once; its record follows.** At the end, the end screen goes out **first**, with
`gameId: null`. Then the room writes the game, its rating and the titles, and a second `room` message carries the
`gameId`. This stays on the main line, so "Play again", "Back to the lobby" and the host's valid / invalid wait for it,
and the game is never lost. The app already shows the rating row and the host's valid / invalid only once `gameId` is set
(`room_end.dart`, `rank_change.dart`), so phones on older builds behave the same. *([Quin Q1]: "Play again" and "Back
to the lobby" show at once, so when the save failed they first try it again, and they're refused until it works.)*
- *Test:* the first message after the last move has `phase: end` and no `gameId`. The next one has the `gameId`, and
  `GET /v1/ranks/game/:id` already answers with the player's change.
- *Test:* "Back to the lobby" sent right after the last move: the game is saved and rated, then the room goes to the
  lobby.
- *Test:* saving the game fails once (a D1 trigger). The end screen is still shown, and the next change saves it
  (today's retry, `phase === 'end' && !gameId`, kept).

**AC4: a phone gets its room socket at once.** The joining phone gets its socket (101), the room, its view and the chat
as soon as the room is saved and broadcast. Presence follows on the line from AC2. The blocks are still read first
(the chat a phone receives depends on them). *(Changed in review, [Quin Q4, R3], Ben agreed: a phone **entering** the
room writes its room code first, one D1 write, so "Invite from Home" 600 ms later always passes. A phone coming back
after a drop, the common case, still gets its socket with no D1 write before it.)*
- *Test:* with presence writes failing (the AC1 trigger), a join and a rejoin after a drop both succeed, with the room
  and the chat.

**AC5: the hub gets out of the way.** The hub accepts the socket and returns it at once. Marking the account online and
sending the `unread` count follow on the hub's own one-at-a-time line. Online or offline is decided **when the write
runs**, from the sockets open at that moment, so a quick open-then-close always ends offline.
- *Test:* connect then disconnect at once leaves `users.online = 0`. Two phones on one account, one closes: still
  online. The `unread` message still arrives after connecting.

**AC6: the work after the answer finishes.** *(Changed in review, [Quin Q6], Ben agreed: `ctx.waitUntil` does nothing
in a Durable Object.)* The work after the answer runs on the object's own line, and the object stays up while that
I/O is in flight. A deploy in the middle can cut it: presence is then stale until the next change (E9, accepted).
- *Test:* AC2, AC4 and AC5 end in the right D1 state. Eviction can't be tested locally.

**AC7: we can see the effect in production.** One log line per room change: what caused it (message, timer, join,
close), the ms until the broadcast went out, and the ms the D1 work after it took. No player data, only the room code.
- *Test:* the line is written with those fields (a unit test on the formatter). After release, the same Workers Logs
  query as section 1, read by Danial.

**AC8: nothing else moves.** The full suite is green (server, engine parity, app). The protocol is unchanged, and phones
on older builds are unaffected. Cloudflare: no extra Durable Object requests; D1 writes equal or fewer, except one more per player entering a room
(R3: the room code first, then status and size). AC7 adds about one log
event per room change (a few thousand a day; the free tier allows 200,000).

## 3. Ben's edge cases
| # | Case | What happens |
|---|---|---|
| E1 | A vote arrives as the vote timer ends | Same as today: one-at-a-time, the timer first ([Quin Q7] kept) |
| E2 | "Play again" tapped the moment the game ends | Waits on the main line until the game is saved and rated (AC3) |
| E3 | The host taps valid / invalid before the `gameId` arrives | The buttons aren't shown before it (app, unchanged). A stale tap gets `phase`, as today |
| E4 | D1 is down for a minute | The game goes on. Friends see stale presence. The game record is retried on the next change, and the rating hourly (`rateMissed`) |
| E5 | A phone rejoins while presence is still being written for someone else | It gets its socket at once (AC4) |
| E6 | The app opens and closes its hub socket at once (a flaky signal) | Ends offline (AC5) |
| E7 | Two phones on one account (hub) | Offline only when the last one closes (AC5, as today) |
| E8 | A phone on an older build | Same messages; `unread` comes a moment after the socket instead of with it. The app takes it at any time (`account.dart`) |
| E9 | Cloudflare evicts the room in the middle of presence writes | Presence may be stale until the next change, as with a D1 error today. Never the game |
| E10 | The room closes while presence writes are waiting | The clear-out goes last on the same line (AC2) |

## 4. [BA] proposals (each for him to take or drop)
- **P1. The Worker reads the session and the user in one query, not two** (`userFromToken`). This saves one round trip on
  every request and every socket. It's next sprint, not this one: it touches sign-in.
- **P2. The connection test** (handoff step 2): build it after this sprint has run for a few days, so it measures what is
  left.
- **P3. Where the database lives.** D1 is in Eastern Europe, and players come in through Milan and London. A copy in
  Western Europe could make every round trip shorter. It's a database move, so look before deciding (the AC7 numbers
  will show it).

## 5. Questions for Alhassan
1. **AC7's log line:** keep it for good, or remove it after two weeks? *(Ben: keep it; it's the only way to see lag
   after the next release.)*
2. **Release:** server only (the Worker deploys from CI on `main`), no app build. *(Ben: yes.)*
3. **AC3:** the end screen comes first, and the rating row and the host's valid / invalid follow a moment later (about
   0.3–1 s). Is that fine? *(Ben: yes; today the whole screen waits that long.)*
4. **P1–P3:** which ones go on the list for later?
