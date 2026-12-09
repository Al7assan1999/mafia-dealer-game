# 6. Rooms, sockets and the three ways to play

## 6.1 Who runs the game

| | Offline | Wi-Fi / Hotspot | Online |
| --- | --- | --- | --- |
| Runs the engine | the phone (`features/offline/offline_game.dart`) | the host phone's `LocalRoom` (`features/wifi/local_room.dart`) | the `Room` Durable Object (`server/src/room.ts`) |
| Transport | none | WebSocket to `http://<host>:8765`, discovery at `/mafia` (`features/wifi/lan.dart`) | WebSocket `wss://…/v1/rooms/:code/ws` |
| Messages | none | the same room messages as online, so the online screens are reused | `RoomIn` / `RoomOut` (`packages/protocol/src/live.ts`) |
| The finished game goes to | nowhere (never logged) | each phone, as a `record` message; optionally to the server for approval | D1 `games` + `game_players`, then the rating |
| Keeps running in the background | n/a | Kotlin `KeepService` (foreground service, wake and Wi-Fi locks) | Cloudflare |

The Wi-Fi room is a Dart port of the Cloudflare Room that sends exactly the same messages; the differences are no
accounts or D1, no blocks, and the record going to the phones (`local_room.dart`, header comment).

## 6.2 Joining an online room

<!-- fig: flows/room-join | Creating and joining an online room -->
```mermaid
sequenceDiagram
  autonumber
  actor H as Host phone
  participant W as Worker (index.ts)
  participant D1 as D1
  participant R as Room DO (code)
  actor P as Player phone
  H->>W: POST /v1/rooms
  W->>D1: INSERT rooms (random 6-digit code)
  W-->>H: { code }
  H->>W: GET /v1/rooms/:code/ws?v=build<br/>subprotocol [mafia.v1, token]
  W->>D1: session token → user
  W->>R: forward (x-user, x-code)
  R->>D1: first join only: the room's host
  R-->>H: 101 socket, then room, view, chatAll
  P->>W: GET /v1/rooms/:code/ws (same way)
  W->>R: forward
  alt game already running and P has no seat
    R-->>P: err "started", close
  else lobby full (20)
    R-->>P: err "room_full", close
  else
    R-->>P: socket accepted
    R-->>H: room (members changed), to every phone
    R-)D1: presence: users.room_code, friends told (off the main line)
  end
```
*Drawn from: `server/src/social.ts` `rooms.post` (lines 27–37), `server/src/index.ts` `socketUser()`, `forward()` and
`/v1/rooms/:code/ws`, `server/src/room.ts` `join()` (lines 332–380), `MAX_MEMBERS`.*

## 6.3 One move, from tap to every phone

The Room handles one message at a time (`serial`). After every change it saves, sets its alarm, **tells every phone
first**, and only then writes to D1, so players never wait for the database (Sprint 27).

<!-- fig: flows/room-move | A move in an online game -->
```mermaid
sequenceDiagram
  autonumber
  actor P as Phone (seat 3)
  participant R as Room DO
  participant E as Engine (step / apply)
  participant S as DO storage
  participant D1 as D1
  P->>R: { t: 'night', choice: 5 }
  R->>R: same as the last one from this phone? ignore (a resend after a drop)
  R->>E: step(record, state, action)
  E-->>R: new state + events (or an error → err to this phone)
  R->>R: rev + 1, keep the events (last 200) for catch-up
  R->>S: save the room
  R->>S: alarm for the next deadline (night / vote / Hunter timer)
  R-->>P: events, room, view (each phone gets only its own seat's view)
  opt the status changed (lobby ↔ game) or the room size
    R-)D1: rooms.status, presence (off the main line)
  end
  opt the game just ended
    R->>D1: saveGame: games + game_players (one batch)
    R->>D1: rateGame (chapter 8), refreshTitles
    R-->>P: room again, now with the gameId
  end
```
*Drawn from: `server/src/room.ts` `commit()` (lines 195–223), `saveGame()` (255–269), `broadcast()` (156–166),
`onMessage()` (`lastIn`, line 440), `packages/engine/src/record.ts` `step()`.*

## 6.4 Timers and dropped phones

<!-- fig: flows/room-alarm | The room's alarm and reconnects -->
```mermaid
flowchart TD
  AL[Room alarm fires] --> N{What ran out?}
  N -->|night timer| SK1[skipPending: who hasn't acted is skipped]
  N -->|Hunter's aim| SK2[skipPending: the Hunter holds fire]
  N -->|vote timer| SK3[skipPending: who hasn't voted abstains]
  N -->|nothing| SW
  SK1 & SK2 & SK3 --> SW[Sweep: sockets silent for 30 s are closed;<br/>a seated living player with no phone is 'away']
  SW --> IDLE{No sockets and idle 12 h?}
  IDLE -->|yes| CL[Close: bye to all, rooms.closed_at,<br/>storage deleted]
  IDLE -->|no| CM[commit or set the next alarm]
  RC[Phone reconnects with ?rev=N] --> RV{N still in the last 200 events?}
  RV -->|yes| EV[The events after N, in order]
  RV -->|no| MS["'missed': the phone takes the full room and view"]
```
*Drawn from: `server/src/room.ts` `tick()` (lines 396–408), `join()` (catch-up, lines 365–370), `STALE_MS`, `IDLE_MS`,
`KEEP_EVENTS`, `close()`; `app/lib/state/room_conn.dart` (`rev`, newest wins).*

A seated, living player away for 2 minutes (`RATING.goneMs`) has **left** the game for the rating (−20, chapter 3).

## 6.5 The Hub: presence and the live bell

Each signed-in app keeps one more socket, to its own **Hub** Durable Object (`/v1/hub/ws`). It marks the account
online, carries friends' presence (online, in a lobby or a game, room size), the unread count and live bell notes.
Keep-alive pings are answered by Cloudflare without waking the Hub.

*Drawn from: `server/src/hub.ts` (header, `setWebSocketAutoResponse`, `pushTo()`, `notify()`),
`packages/protocol/src/live.ts` (`HubOut`: `presence`, `note`, `unread`).*

## 6.6 The hourly and nightly jobs

The Worker's `scheduled` handler runs every hour at minute 23 (`triggers.crons` in `server/wrangler.jsonc`):

| When | What | Code |
| --- | --- | --- |
| every hour | Wi-Fi requests past their 48 h window become `expired`; their hosts are told | `wifi.ts` `expire()` |
| every hour | Online games the room couldn't rate (a D1 error) are rated, 5 at a time | `ratings.ts` `rateMissed()` |
| 03:00 UTC | Stats totals counted again from every game (the safety net) | `stats.ts` `refreshTitles(…, 'rebuild')` |

*Drawn from: `server/src/index.ts` `scheduled` (lines 91–96).*
