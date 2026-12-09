# 8. How ratings are written

The rules for a rating change live in the engine (`packages/engine/src/rating.ts`, chapter 3). The server applies them
in `server/src/ratings.ts` through four entry points:

| Entry point | Called by | Does |
| --- | --- | --- |
| `rateGame()` | the Room, as it saves a finished online game | Rates one game, **once** |
| `rateMissed()` | the hourly cron | Rates valid online games that have no `rated` row (the room's rating failed) |
| `syncRating()` | `PATCH /v1/games/:id` (the host's "counts" mark) | Takes a game's changes back, or puts them back |
| `rateAll()` | `server/scripts/ratings.ts` | Recalculates everything from the records, in order (pure; the script writes SQL) |

## 8.1 Rating a game as it ends

<!-- fig: flows/rate-game | rateGame: one game, rated once -->
```mermaid
sequenceDiagram
  autonumber
  participant R as Room DO
  participant RT as ratings.ts
  participant EN as engine (rating.ts, view.ts)
  participant D1 as D1
  R->>D1: saveGame: INSERT games + game_players
  R->>RT: rateGame(game, seats, leavers)
  RT->>D1: SELECT games played (mode '*', season 'all') per account
  RT->>EN: changesFor: winners(), perf(), mvp(), rateRole(), ratingChange()
  Note over RT,EN: leavers count as removed: no points, never MVP, result 'left'
  RT->>D1: one batch
  Note over D1: 1. INSERT rated (game_id) — fails if already rated, so the batch is all or nothing<br/>2. INSERT rating_changes (audit rows)<br/>3. UPSERT ratings ×4 per account (mode/all × season/all)<br/>4. all-time rating = MAX(season ratings)<br/>5. UPSERT role_stats
  alt the batch failed because the game was rated before
    RT-->>R: [] (nothing to do)
  else a D1 error
    RT-->>R: error logged, rateMissed rates it within the hour
  end
```
*Drawn from: `server/src/room.ts` `saveGame()` (lines 255–269), `server/src/ratings.ts` `rateGame()` (line 71),
`writes()` (line 49), `changesFor()` (line 18).*

D1 allows at most 100 bound values per statement, so the inserts are split into multi-row chunks (`inserts()`).

## 8.2 "Doesn't count", and back

<!-- fig: flows/sync-rating | syncRating: the host's 'counts' mark -->
```mermaid
flowchart TD
  A["Host: PATCH /v1/games/:id { valid }"] --> B[UPDATE games.valid]
  B --> C{Online game?}
  C -->|no| Z[Nothing to rate]
  C -->|yes| D{"valid = 0 and rated (active)?"}
  D -->|yes| T["Take back: rated.active = 0<br/>the same writes with sign −1<br/>(rating_changes deleted)"]
  D -->|no| E{"valid = 1 and not active?"}
  E -->|never rated| RG[rateGame from the record]
  E -->|taken back before| P["Put back: replay the record,<br/>rated.active = 1, writes with sign +1"]
  E -->|already active| Z
  T & RG & P --> TT[refreshTitles: totals and titles follow]
```
*Drawn from: `server/src/social.ts` `games.patch` (lines 199–206), `server/src/ratings.ts` `syncRating()` (line 88),
`flip()`. The `rated` row's delete-then-insert makes two calls at the same moment fail one batch instead of applying twice.*

## 8.3 The recalculation

Used once for 1.7.0 and again on 2026-12-09 when the MVP points changed. It reads production **read-only** and writes a
SQL file; nothing is applied without Alhassan's OK.

<!-- fig: flows/recalc | The recalculation (server/scripts/ratings.ts) -->
```mermaid
flowchart TD
  A["node scripts/ratings.ts"] --> Q["Read-only SELECTs through wrangler<br/>(the script refuses anything but SELECT)"]
  Q --> G[Valid online games with a record, oldest first,<br/>their seats, and the leavers kept in rated.left]
  G --> RP[replay each record with the engine]
  RP -->|refused| REF[Listed as refused]
  RP -->|ok| RA["rateAll(): every game in order from 1,000<br/>placement counted as it goes"]
  RA --> BEST[All time = best season]
  BEST --> OUT["Prints the dry run (board, this season)<br/>and writes scripts/out/ratings-apply.sql"]
  OUT --> OK{Alhassan's OK}
  OK -->|yes| AP["wrangler d1 execute --remote --file …<br/>(empties and refills the four tables: idempotent)"]
  OK -->|no| STOP[Nothing changes]
```
*Drawn from: `server/scripts/ratings.ts` (header and body), `server/src/ratings.ts` `rateAll()` (line 139).
Recommended order (in the script's header): run the dry run again right before, apply in a quiet hour, try it on a
local copy first.*

## 8.4 Reading the ratings

| Route | Answers |
| --- | --- |
| `GET /v1/ranks?mode=&scope=global\|friends&season=current\|all` | The board (top 100) with tiers, my own row and how many games I still need |
| `GET /v1/ranks/roles` | The best 10 players of each role |
| `GET /v1/ranks/player/:uid` | A profile: all-time and season rating, tier, per-role numbers, best role |
| `GET /v1/ranks/game/:id` | My change in one game (the end screen: "+18 · Gold 1,214") |

*Drawn from: `server/src/ratings.ts` `rankRoutes` (lines 185–243).*
