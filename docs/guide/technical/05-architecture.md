# 5. Architecture

## 5.1 The system

<!-- fig: diagrams/system | The system and what it talks to -->
```mermaid
flowchart LR
  subgraph PHONE["Android phone"]
    APP["Flutter app<br/>(app/)"]
    DE["Dart engine<br/>(packages/engine_dart)"]
    APP --- DE
  end
  subgraph LAN["Same Wi-Fi / hotspot"]
    HOST["Host phone's Wi-Fi room<br/>port 8765 (Dart port of the Room)"]
  end
  subgraph CF["Cloudflare"]
    W["Worker: Hono REST API /v1<br/>(server/src/index.ts)"]
    RO["Room Durable Object<br/>one per room code"]
    HU["Hub Durable Object<br/>one per account"]
    D1[("D1 (SQLite)<br/>accounts, games, ratings")]
    TE["TypeScript engine<br/>(packages/engine)"]
    RE["mafia-relay Worker<br/>(old app's groups)"]
    W --> RO & HU
    W --> D1
    RO --> D1
    RO --- TE
    W --- TE
    W -->|service binding OLD_RELAY| RE
  end
  APP -->|HTTPS + Bearer token| W
  APP -->|WebSocket /v1/rooms/:code/ws| RO
  APP -->|WebSocket /v1/hub/ws| HU
  APP <-->|WebSocket| HOST
  W -->|FCM HTTP v1| FCM["Firebase Cloud Messaging"]
  FCM -->|push| APP
  W -->|email codes| RS["Resend"]
  APP -->|Google sign-in| GG["Google (Credential Manager)"]
  APP -->|self-update APK| GH["GitHub Releases"]
  APP -->|in-app update| GP["Google Play"]
```
*Drawn from: `server/src/index.ts` (routes, `forward()`, `scheduled`), `server/src/legacy.ts` (`OLD_RELAY`),
`server/src/push.ts`, `server/src/auth.ts`, `app/lib/features/wifi/lan.dart` (`lanPort`),
`app/lib/features/update/updater.dart`.*

## 5.2 The monorepo

<!-- fig: diagrams/monorepo | Packages and who uses whom -->
```mermaid
flowchart TB
  ENG["packages/engine<br/>TypeScript rules: setup, game, view, record, rating"]
  PROT["packages/protocol<br/>REST + socket message shapes (zod)"]
  DART["packages/engine_dart<br/>Dart copy of the engine"]
  FIX[("packages/engine/fixtures<br/>shared test games (records*.json, mvp.json)")]
  SRV["server<br/>Cloudflare Worker + Durable Objects + D1 migrations"]
  APP["app<br/>Flutter (Android)"]
  DOC["docs/guide<br/>this guide (build.mjs imports the engine)"]
  PROT --> ENG
  SRV --> ENG
  SRV --> PROT
  APP --> DART
  ENG -->|writes| FIX
  DART -->|must replay identically| FIX
  DOC --> ENG
```
*Drawn from: `package.json` (workspaces `packages/*`, `server`), `server/package.json` (dependencies),
`packages/protocol/src/live.ts` (imports `@mafia/engine`), `packages/engine_dart/test/engine_test.dart`
(`../engine/fixtures/records.json`), `app/pubspec.yaml`.*

| Folder | Language | What it holds |
| --- | --- | --- |
| `packages/engine/src` | TypeScript | `setup.ts` (modes, decks, dealing), `game.ts` (the state machine), `view.ts` (what each seat sees, the MVP), `record.ts` (records and replay), `rating.ts` (points and rating values), `types.ts` |
| `packages/engine_dart/lib/src` | Dart | The same six files, line for line |
| `packages/protocol/src` | TypeScript | `index.ts` (REST bodies), `live.ts` (room and hub messages, `SUBPROTOCOL`) |
| `server/src` | TypeScript | `index.ts` (the Worker), `room.ts` (Room DO), `hub.ts` (Hub DO), `ratings.ts`, `stats.ts`, `totals.ts`, `wifi.ts`, `legacy.ts`, `social.ts`, `users.ts`, `auth.ts`, `push.ts`, `safety.ts`, `feedback.ts`, `chat.ts`, `lib.ts` |
| `server/migrations` | SQL | D1 schema, `0001`–`0018` (chapter 7) |
| `server/scripts/ratings.ts` | TypeScript | The rating recalculation (chapter 8) |
| `app/lib` | Dart | `core/`, `state/`, `features/<area>/` (5.4) |

## 5.3 One set of rules, two engines

The server runs online games with the TypeScript engine; phones run offline and Wi-Fi games with the Dart engine. The
two must give the same result for the same game. Every game is kept as a **record**: the dealt roles plus every action
with its time and the random draws it used, so anyone can replay it.

<!-- fig: flows/engine-parity | How the two engines are kept equal -->
```mermaid
flowchart LR
  P["TS random-game player<br/>(packages/engine/test/play.ts)"] --> R["Records<br/>fixtures/records*.json"]
  R --> TS["TS tests: replay() reaches<br/>the same winner and log"]
  R --> DT["Dart tests: the Dart replay reaches<br/>the same winner and log"]
  P2["Dart random-game player<br/>(line-by-line copy, same seeds)"] --> DT
  N["Nightly CI: random games for 25 min"] --> TS
  CI["CI on every push: Dart engine job"] --> DT
```
*Drawn from: `packages/engine/src/record.ts` (`GameRecord`, `step()`, `replay()`), `packages/engine_dart/test/engine_test.dart`
(header), `.github/workflows/ci.yml` (job `app`, step "Dart engine (parity with packages/engine)"),
`.github/workflows/nightly.yml`.*

Records also let the server **trust** games it didn't run: a Wi-Fi game is replayed before it may join online history
(4.5), and the rating replays records to recalculate (chapter 8). Old records keep replaying: new rules are stored in
the game (`rv`, `tieSkip`), so a record from before a rule change still reaches its own result.

## 5.4 The app

The app is split into layers, enforced by `app/test/architecture_test.dart` (rules in `docs/architecture.md`).

<!-- fig: diagrams/app-layers | The app's layers -->
```mermaid
flowchart TB
  MAIN["main.dart, app.dart<br/>start-up, MaterialApp"] --> FEAT
  FEAT["features/&lt;area&gt;/<br/>home, online, room, chat, offline, wifi, history, stats,<br/>friends, notifications, account, settings, update, …"] --> STATE
  FEAT --> CORE
  STATE["state/<br/>Account, RoomConn, ActiveRoom, models<br/>(ChangeNotifier controllers)"] --> CORE
  CORE["core/<br/>api, prefs, audio, push, auth, ui, feedback, version"]
  ENGD["mafia_engine (Dart)"]
  FEAT --> ENGD
  CORE -->|"ui: role colours"| ENGD
```
*Drawn from: `docs/architecture.md` (layers table), `app/lib/` folders. State never imports a screen; no file over 500
lines.*
