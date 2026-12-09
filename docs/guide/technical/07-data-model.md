# 7. The database (D1)

One D1 (SQLite) database, `mafia-dealer-game`, bound as `DB`. Every table is `STRICT`; times are milliseconds since
1970. The schema is built by `server/migrations/0001`–`0018`; each has a rollback in `server/rollbacks/`. CI applies new
migrations before every deploy (chapter 9). Live room state is **not** in D1: each Room and Hub Durable Object keeps its
own storage, deleted when the room closes.

## 7.1 Accounts, friends and the bell

<!-- fig: diagrams/er-accounts | Accounts, sessions, friends, the bell, safety -->
```mermaid
erDiagram
  users ||--o{ identities : "signs in with"
  users ||--o{ sessions : "has devices"
  sessions ||--o| push_tokens : "one FCM token"
  users ||--o| avatars : "photo"
  users ||--o| saved : "names + last setup"
  users ||--o{ friendships : "a"
  users ||--o{ friendships : "b"
  users ||--o{ notifications : "receives"
  users ||--o{ bell_notes : "receives"
  users ||--o{ blocks : "blocks"
  users ||--o{ reports : "reports / is reported"
  users ||--o{ feedback : "sends"
  users ||--o{ rooms : "hosts"
  users {
    TEXT id PK
    TEXT handle UK "3-20 chars, public"
    TEXT display "1-18 chars"
    INTEGER online "presence"
    TEXT room_code "presence"
    TEXT room_status "'' | lobby | game"
    INTEGER room_size
    INTEGER on_board "show me on the board"
    INTEGER banned_at
  }
  identities { TEXT kind PK "email | google" TEXT subject PK TEXT user_id FK TEXT email }
  sessions { TEXT id PK TEXT token_hash UK TEXT user_id FK TEXT device INTEGER expires_at }
  push_tokens { TEXT session_id PK TEXT user_id FK TEXT token UK TEXT lang }
  friendships { TEXT a PK TEXT b PK TEXT requested_by TEXT status "pending | accepted" }
  notifications { TEXT id PK TEXT user_id FK TEXT from_id FK TEXT kind TEXT room_code INTEGER expires_at INTEGER handled_at TEXT result }
  bell_notes { TEXT id PK TEXT user_id FK TEXT kind TEXT data "JSON" }
  rooms { TEXT code PK INTEGER created_at PK TEXT host_id FK TEXT status INTEGER closed_at }
  blocks { TEXT blocker_id PK TEXT blocked_id PK }
  reports { TEXT id PK TEXT reporter_id FK TEXT reported_id FK TEXT reason TEXT snapshot TEXT status }
  feedback { TEXT id PK TEXT user_id FK TEXT kind "idea | problem" TEXT text BLOB image TEXT status TEXT reply }
```
*Drawn from: `server/migrations/0001_init.sql`, `0002_live.sql`, `0004_saved.sql`, `0005_safety.sql`,
`0006_push_wifi.sql`, `0007_stats_legacy.sql`, `0008_bell_history.sql`, `0009_room_size.sql`, `0012_feedback.sql`,
`0018_feedback_reply.sql`. Not drawn: `email_codes`, `rate_limits`, `avatars`, `saved` columns.*

## 7.2 Games, ratings and history

<!-- fig: diagrams/er-games | Games, Wi-Fi requests, the old app, totals and ratings -->
```mermaid
erDiagram
  games ||--|{ game_players : "seats"
  users |o--o{ game_players : "plays (NULL after account deletion)"
  wifi_requests ||--|{ wifi_seats : "seats to confirm"
  wifi_requests |o--o| games : "approved → source 'wifi'"
  legacy_games ||--|{ legacy_seats : "seats"
  legacy_claims }o--|| users : "old name linked to"
  games ||--o| rated : "rated once"
  games ||--o{ rating_changes : "one per account seat"
  users ||--o{ rating_changes : "audit rows"
  users ||--o{ ratings : "per mode and season"
  users ||--o{ role_stats : "per role"
  games {
    TEXT id PK
    TEXT host_id FK
    TEXT winner "mafia | citizens | jester | killer | lovers | draw"
    INTEGER days
    INTEGER valid "the host's 'counts' mark"
    TEXT rules "JSON"
    TEXT log "JSON, engine events"
    TEXT stats "JSON, engine Stats"
    TEXT record "JSON GameRecord, replayable"
    TEXT source "online | wifi"
    INTEGER played_at
  }
  game_players { TEXT game_id PK INTEGER seat PK TEXT user_id FK TEXT name TEXT role INTEGER alive }
  wifi_requests { TEXT id PK TEXT host_id FK TEXT record "raw" TEXT record_hash INTEGER rules_version TEXT status TEXT reason INTEGER expires_at TEXT game_id FK }
  wifi_seats { TEXT request_id PK INTEGER seat PK TEXT user_id FK TEXT answer "yes | no" }
  legacy_games { TEXT id PK "hash of the game" TEXT importer_id FK TEXT group_code TEXT raw INTEGER valid TEXT winner }
  legacy_seats { TEXT game_id PK INTEGER seat PK TEXT name TEXT name_key TEXT role }
  legacy_claims { TEXT name_key PK TEXT user_id FK }
  rated { TEXT game_id PK INTEGER active "1 counts, 0 taken back" TEXT left "JSON seats that left" }
  rating_changes { TEXT game_id PK TEXT uid PK INTEGER seat TEXT mode TEXT season TEXT role TEXT result INTEGER base REAL size REAL place INTEGER mvp INTEGER change INTEGER perf }
  ratings { TEXT uid PK TEXT mode PK "a mode or *" TEXT season PK "YYYY-MM or all" INTEGER rating INTEGER games INTEGER wins }
  role_stats { TEXT uid PK TEXT role PK INTEGER games INTEGER wins INTEGER perf }
```
*Drawn from: `server/migrations/0015_wave2.sql` (`games`, `game_players` as rebuilt), `0006_push_wifi.sql`
(`wifi_requests`, `wifi_seats`, `games.source`), `0007_stats_legacy.sql` (`legacy_*`), `0017_ratings.sql`. `rated` and
`rating_changes.game_id` have no foreign key (a deleted game is cleaned by the recalculation).*

The other tables:

| Table | Holds | Written by |
| --- | --- | --- |
| `settings` | JSON rows: `wifi_rules`, `old_players` (real and test names), `titles` (current holders), `latest_release` (the app's update check) | `wifi.ts`, `legacy.ts`, `stats.ts`, `release.yml` |
| `totals`, `counted` | Running stats totals per player key, source and day, for the stats board and titles | `totals.ts` (each game; rebuilt nightly) |
| `email_codes`, `rate_limits` | Sign-in codes (hashed) and per-key limits | `auth.ts`, `lib.ts` `allow()` |

## 7.3 How the schema grew

<!-- gen:migrations -->
| Migration | Added | What it did |
| --- | --- | --- |
| `0001_init.sql` | 2026-11-19 | Accounts, sign-in, sessions, avatars and friends. |
| `0002_live.sql` | 2026-11-19 | Live play: online rooms, presence, the bell (invites, join requests, friend notes) and online game history. |
| `0003_records.sql` | 2026-11-22 | Sprint 1 (S1-6): a finished online game keeps its record (the dealt game plus every action in order), so the engine can replay and check it. |
| `0004_saved.sql` | 2026-11-22 | Sprint 3 (S3-5): an account's saved player names (the setup's chips) and its last setup, as JSON. |
| `0005_safety.sql` | 2026-11-22 | Sprint 5 (S5-2): Google Play's user-generated-content rule. |
| `0006_push_wifi.sql` | 2026-11-23 | Sprint 7: push notifications (S7-1) and Wi-Fi games added to online history by automatic rules (S7-2). |
| `0007_stats_legacy.sql` | 2026-11-23 | Sprint 8: the Everyone leaderboard switch, bell notes of any kind (titles taken), and the old app's game history imported from its Group history (only games whose every name is on the real-player list). |
| `0008_bell_history.sql` | 2026-11-23 | Sprint 9 (S9-5 AC2): the bell keeps handled items 24 h, read-only with their result, instead of deleting them. |
| `0009_room_size.sql` | 2026-11-23 | Sprint 12 (P3): how many players are in a friend's room, shown next to "In a room" / "In a game" in the drawer. |
| `0010_new_roles.sql` | 2026-11-25 | Sprint 17 (1.0.0): the Sniper and the Jester. |
| `0011_bodyguard.sql` | 2026-11-25 | Sprint 18 (1.1.0): the Bodyguard. |
| `0012_feedback.sql` | 2026-11-26 | Sprint 19 (1.2.0): the suggestions box. |
| `0013_title_tie.sql` | 2026-11-26 | 1.2.1 hotfix: Best Doctor went from Alhassan to Sami on a 13-13 tie (the first in the game list won a tie). |
| `0014_new_roles_13.sql` | 2026-11-26 | Sprint 20 (1.3.0): the Hunter, the Mayor and the Watcher (the Framer is a Mafia seat, stored as 'mafia'). |
| `0015_wave2.sql` | 2026-11-27 | Sprint 21 (1.4.0): the Serial Killer, Cupid and the Silencer (a Mafia seat, stored as 'mafia'), and the new endings. |
| `0016_totals.sql` | 2026-11-29 | Sprint 22 (1.5.0, D2): running totals for the board and the titles, so an app start reads a row per player instead of every game ever played. |
| `0017_ratings.sql` | 2026-12-03 | Sprint 24 (1.7.0): the points rating (docs/sprint-24-prd.md). |
| `0018_feedback_reply.sql` | 2026-12-09 | 1.7.2: the admin can reply to a suggestion or a problem (the player sees it under "My messages" and gets a push). |
<!-- /gen -->

SQLite can't change a `CHECK`, so new roles and winners (0010, 0011, 0014, 0015) rebuild `games` / `game_players`
with wider checks and copy the rows across.
