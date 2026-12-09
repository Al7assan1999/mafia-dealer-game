# 4. Accounts, friends, history and the old app

## 4.1 Three ways to play

| | Offline | Wi-Fi / Hotspot | Online |
| --- | --- | --- | --- |
| Phones | one, passed around | one per player, same network | one per player, anywhere |
| Account needed | no | no (a guest can play) | yes |
| Who runs the game | the phone (Dart engine) | the host's phone (Dart engine) | the server (TypeScript engine) |
| Logged | never | on the phones; into online history only if approved (4.5) | always, in online history |
| Rated (chapter 3) | no | no | yes |

*Drawn from: `CONTEXT.md` decisions of 2026-11-22; `app/lib/features/offline/`, `app/lib/features/wifi/`,
`server/src/room.ts`.*

## 4.2 Signing in

No username or password. A player signs in with Google or with a 6-digit code sent by email, and picks a public
@handle for friends (emails are never shown). Each device gets its own session.

<!-- fig: flows/sign-in | Signing in -->
```mermaid
flowchart TD
  A[Sign in] --> G{How?}
  G -->|Google| GG[Android Credential Manager<br/>gives a Google ID token]
  GG --> GV[Server checks the token's signature,<br/>issuer and audience]
  G -->|Email| E1["POST /v1/auth/email/start<br/>(5 mails an hour per address)"]
  E1 --> E2[6-digit code by email,<br/>valid 10 minutes, 5 tries]
  E2 --> E3[POST /v1/auth/email/verify]
  GV & E3 --> ID{Identity known?}
  ID -->|no| NEW[New account]
  ID -->|yes| OLD[That account]
  NEW & OLD --> S["New session: random token, stored hashed,<br/>one per device, 180 days"]
  S --> H[The app keeps the token in secure storage<br/>and sends it as a Bearer token]
```
*Drawn from: `server/src/auth.ts` (`CODE_TTL`, `CODE_TRIES`, `SESSION_TTL`, `MAIL_PER_HOUR`, routes
`/email/start`, `/email/verify`, `/google`), `server/migrations/0001_init.sql` (`identities`, `sessions`).*

## 4.3 Friends, invites and join requests

<!-- fig: flows/friends | Friends, invites and join requests -->
```mermaid
sequenceDiagram
  autonumber
  actor A as Player A
  participant S as Server
  actor B as Player B
  A->>S: Friend request to @b
  S-->>B: Bell note (live) or push "A wants to be your friend"
  B->>S: Accept
  S-->>A: "B accepted your friend request"
  Note over A,B: Friends see each other online and in a lobby or a game (unless "show online" is off)
  A->>S: Create a room (6-digit code)
  A->>S: Invite B to room 123456
  S-->>B: "A invited you to room 123456"
  B->>S: Join the room's socket
  Note over A,B: Or the other way round
  B->>S: Join request to A (A is in an open lobby)
  S-->>A: "B wants to join your room"
  A->>S: Invite B (answers the request)
  S-->>B: "A let you in. Tap to join."
```
*Drawn from: `server/src/users.ts` (`requests` routes, `MAX_FRIENDS` = 300), `server/src/social.ts` (`rooms`,
`invites`, `joinRequests`; 10 rooms and 30 invites an hour), `server/src/hub.ts` (presence).*

## 4.4 The bell and push notifications

Everything addressed to one person goes the same way: **live through their hub socket when the app is open, else a
push through Firebase**. Invites and join requests expire after 30 minutes, other notes after 7 days; the bell keeps
its history for 30 days.

<!-- fig: flows/notify | How a notification reaches a player -->
```mermaid
flowchart LR
  E["Something for player X<br/>(invite, friend request, Wi-Fi confirm, title lost, reply…)"] --> N[Saved in D1<br/>notifications / bell_notes]
  N --> H{X's app open?<br/>hub socket connected}
  H -->|yes| LIVE[Live bell note through the Hub]
  H -->|no| P[FCM push to each of X's devices<br/>in the device's language]
  P --> CH["Android channel:<br/>invites · friends · approvals · titles"]
  P -.->|FCM says the token is gone| DEL[Token deleted]
```
*Drawn from: `server/src/hub.ts` `notify()` (lines 118–127), `pushTo()`, `INVITE_TTL`, `NOTE_TTL`;
`server/src/push.ts` (`PushMsg.channel`, `PushKind`); `server/src/social.ts` `BELL_KEEP_MS`.*

App updates use push topics instead (`updates_en`, `updates_ar`), for the GitHub build only (chapter 9).

## 4.5 A Wi-Fi game into online history

A Wi-Fi game is played without the server. After it, the host can ask for it to join online history. Automatic rules
judge it at once, then every other player confirms from their bell.

<!-- fig: flows/wifi-approval | A Wi-Fi game asks to join online history -->
```mermaid
stateDiagram-v2
  [*] --> judged: host sends the game record + who sat where
  judged --> rejected: a check fails (reason kept)
  judged --> pending: all checks pass
  pending --> approved: every player answered "Confirm"
  pending --> declined: any player answered "Not me"
  pending --> expired: not all answered within 48 h (hourly job)
  approved --> [*]: saved in games with source 'wifi'
  rejected --> [*]
  declined --> [*]
  expired --> [*]
  note right of judged
    In order, the first failure is the reason:
    replay: the record replays on the server's engine to a winner
    seats: every seat is a known account, the host among them
    players: 4–20
    short: at least 60 s per round
    old: ended in the last 7 days
    dup: not already pending or approved
    (and at most 10 requests per host a day)
  end note
```
*Drawn from: `server/src/wifi.ts` `judge()` (line 36), routes `POST /`, `POST /:id/answer`, `expire()`; limits in
D1 `settings.wifi_rules` (`server/migrations/0006_push_wifi.sql`), each request keeps the rules version that judged it.*

## 4.6 History

| Tab | What it shows | Source |
| --- | --- | --- |
| Online | My last 100 online games, each with its MVP | `GET /v1/games`, `GET /v1/games/:id` (the page replays the record) |
| Wi-Fi | Games kept on this phone; my approval requests and their state; approved games I played in | the phone; `GET /v1/wifi-requests` |
| Old app | Games imported from the old app under my linked name (the admin sees all) | `GET /v1/legacy/games` |

The host of an online game can mark it "doesn't count" (`PATCH /v1/games/:id`): it leaves the stats and the rating,
and comes back if marked again. History also has a filter and can hide games.

## 4.7 The old app's games

The old sideloaded app could upload a phone's games to its "Group history" on the old relay. The new server reads such
a group by its 8-character code, **server to server**; the old app and relay are never changed. Only the admin imports.

<!-- fig: flows/old-import | Importing the old app's games -->
```mermaid
flowchart TD
  A[Admin: History, Old app, import code] --> B["Server asks the old relay for the group<br/>(service binding OLD_RELAY)"]
  B --> C{Group exists?}
  C -->|no| NF[Not found]
  C -->|yes| D[Each game checked: 4–20 names, roles,<br/>winner, days; broken entries skipped]
  D --> E[Saved once per game<br/>id = hash of the game, duplicates ignored]
  E --> F{Every name in the game<br/>marked a real player?}
  F -->|yes| CNT[Counts in stats and titles]
  F -->|"no: waiting"| WAIT[Kept, waiting for the admin's<br/>Profile, Old players marks]
  F -->|a test name| NEVER[Never counts]
```
*Drawn from: `server/src/legacy.ts` (header comment, `OldGame`, `POST /import` lines 47–79), `settings.old_players`,
`server/migrations/0007_stats_legacy.sql` (`legacy_games`, `legacy_seats`, `legacy_claims`).*

## 4.8 Safety and the suggestion box

- **Block**: a blocked player can't friend you, and chat isn't delivered across a block inside a room.
- **Report** from the chat: kept with a snapshot for the admin, who dismisses it or **bans** (the account is signed
  out everywhere and can't sign in again).
- **Suggestion box**: an idea or a problem with one screenshot (up to 300 KB); the admin marks it read or done and can
  reply; the player gets a push.

*Drawn from: `server/src/safety.ts`, `server/src/feedback.ts`, `server/src/room.ts` (`blocks`),
`server/migrations/0005_safety.sql`, `0012_feedback.sql`, `0018_feedback_reply.sql`.*
