# 3. MVP, performance points and the points rating

Two separate scores come out of every finished game:

- **Performance points** say how well each player played their role. The player with the most points on the winning
  side is the **MVP** (player of the game). Every game has them: offline, Wi-Fi and online.
- The **points rating** (start 1,000, tiers Bronze to Master) moves after each **online** game only. It depends on the
  role played, the result, the lobby size and whether the player is still in placement; the MVP gets +5 on top.

Every number in this chapter lives once, in `packages/engine/src/rating.ts` (`PERF`, `BASE`, `RATING`, `TIERS`). The
Dart engine mirrors `PERF` and `perf()`, and a parity test holds them equal. The tables and charts below are generated
from that file by `docs/guide/build.mjs`.

## 3.1 Performance points

<!-- gen:perf -->
| Role | For | Points |
| --- | --- | --- |
| Town (not the Mayor) | Each day vote for a Mafia who was voted out | +4 |
| Town (not the Mayor) | Alive at the end | +3 |
| Detective | Each check that found a Mafia | +5 |
| Detective | Each check of a non-Mafia (a framed check or the Godfather is no fault) | -1 |
| Doctor | Each save | +4 |
| Mayor | Each vote, after revealing, for a Mafia who was voted out | +4 |
| Bodyguard | Each time he took a hit meant for the town | +7 |
| Hunter | His shot | +7 |
| Cupid | His Lovers both on the winning side | +6 |
| Mafia | Each kill he voted for that landed | +5 |
| Mafia | Alive at the end | +3 |
| Godfather | Each kill he voted for that landed | +6 |
| Godfather | Each night his pick broke a split vote | +3 |
| Framer | The player he framed was voted out next day, not Mafia | +6 |
| Silencer | Each silence of a Detective, Doctor or Mayor | +4 |
| Silencer | Each silence of anyone else | +2 |
| Jester | Each vote he got (capped at 10 points) | +2 |
| Jester | Voted out: his win | +20 |
| Serial Killer | Each kill | +6 |
<!-- /gen -->

A player the host removed (or who left an online game) has no points and can't be the MVP. The "town" rows apply to
every town role except the Mayor, who has his own vote points (since 2026-12-09).

<!-- chart: perf -->
![Performance points per action](../charts/perf.svg)

*Drawn from: `packages/engine/src/rating.ts` `PERF` (lines 41–45) and `perf()` (lines 87–124). The facts it counts
(`votes`, `hits`, `checks`, `guards`, …) are written by the engine while the game is played: `Stats` in
`packages/engine/src/types.ts`, filled in `resolveNight()` and `verdict()` (`game.ts`).*

## 3.2 Choosing the MVP

<!-- fig: flows/mvp | Choosing the MVP (mvp) -->
```mermaid
flowchart TD
  A[Game over] --> W{Who won?}
  W -->|Jester| J[MVP: the Jester]
  W -->|Serial Killer| K[MVP: the Serial Killer]
  W -->|Draw| N[No MVP]
  W -->|Mafia, town or Lovers| S[Candidates: the winning side<br/>minus removed players and leavers]
  S --> R1[Most performance points]
  R1 -->|tie| R2[Fewer wrong votes<br/>judged from the voter's side]
  R2 -->|tie| R3[Stayed in the game longest]
  R3 -->|tie| R4[Lower seat]
  R1 & R2 & R3 & R4 --> P{Points above 0?}
  P -->|yes| MP["MVP, with the points and what they were for"]
  P -->|"no (not Lovers)"| ML["MVP as 'the last one standing'"]
```
*Drawn from: `packages/engine/src/view.ts` `mvp()` (lines 166–185).*

## 3.3 The rating change for one game

A game is rated when it is an **online** game that finished with a winner and had at least 4 players. Each signed-in
seat gets one change.

<!-- fig: flows/rating-change | One seat's rating change (ratingChange) -->
```mermaid
flowchart TD
  A[Online game ends, 4+ players] --> L{Did the player leave?<br/>left the room, kicked, or away 2 min while alive}
  L -->|yes| LEFT["−20, nothing else"]
  L -->|no| D{Draw?}
  D -->|yes| ZERO["0"]
  D -->|no| R{Won?}
  R -->|yes| BW[Base: the role's win points]
  R -->|no| BL[Base: the role's loss points]
  BW & BL --> SZ["× lobby size<br/>(4–6: ×1, 7–10: ×1.25, 11–15: ×1.5, 16–20: ×1.75)"]
  SZ --> PL{"One of the player's<br/>first 10 rated games?"}
  PL -->|yes| X15["× 1.5 (placement)"]
  PL -->|no| X1["× 1"]
  X15 & X1 --> RD[Round once, half away from zero]
  RD --> MVP{MVP?}
  MVP -->|yes| P5["+5"]
  MVP -->|no| P0["+0"]
  P5 & P0 --> OUT[Change added to four ratings:<br/>this mode and all modes,<br/>this season and all time]
```
*Drawn from: `packages/engine/src/rating.ts` `ratingChange()` (lines 74–80), `sizeX()`, `roundChange()`, `RATING`;
`server/src/ratings.ts` `changesFor()` (line 18); leaving: `server/src/room.ts` `drop()`, `settleAway()`,
`leavers()` with `RATING.goneMs`.*

### Win and loss points per role

<!-- chart: base -->
![Win and loss points per role](../charts/base.svg)

<!-- gen:base -->
| Role | Win | Loss |
| --- | --- | --- |
| Citizen | +11 | -15 |
| Doctor | +14 | -15 |
| Detective | +16 | -15 |
| Mayor | +16 | -18 |
| Bodyguard | +16 | -15 |
| Hunter | +14 | -15 |
| Cupid | +14 | -15 |
| Sniper | +16 | -15 |
| Watcher | +14 | -15 |
| Mafia | +19 | -12 |
| Godfather | +21 | -12 |
| Framer | +18 | -12 |
| Silencer | +18 | -12 |
| Jester | +40 | -20 |
| Serial Killer | +45 | -20 |
<!-- /gen -->

The Godfather, the Framer and the Silencer are rated as their own roles. Each side's win points were scaled so an
average player breaks even (`BASE`, `rating.ts` lines 12–17).

### Lobby size

<!-- chart: size -->
![Lobby size multiplier](../charts/size.svg)

### Worked examples

Computed by `ratingChange()` itself when this guide is built:

<!-- gen:examples -->
| Case | Base | × size | × placement | MVP | Change |
| --- | --- | --- | --- | --- | --- |
| A Detective wins an 8-player game, in placement, and is the MVP | 16 | 1.25 | 1.5 | +5 | **+35** |
| A Mafia loses a 12-player game | -12 | 1.5 | 1 | — | **-18** |
| A Citizen wins a 5-player game | 11 | 1 | 1 | — | **+11** |
| The Serial Killer wins a 16-player game (MVP) | 45 | 1.75 | 1 | +5 | **+84** |
| The Godfather loses a 9-player game, in placement | -12 | 1.25 | 1.5 | — | **-23** |
| A player leaves a 10-player game in progress | -20 | 1 | 1 | — | **-20** |
<!-- /gen -->

## 3.4 Tiers

<!-- chart: tiers -->
![Tier ladder](../charts/tiers.svg)

<!-- gen:tiers -->
| Tier | From rating |
| --- | --- |
| Bronze | below 1000 |
| Silver | 1000 |
| Gold | 1200 |
| Platinum | 1400 |
| Master | 1600 |

Everyone starts at 1000 (Silver).
<!-- /gen -->

## 3.5 Seasons and all-time

- A **season** is a calendar month. A game counts in the month it ended in, by Gulf time (UTC+3), so a game at
  01:00 on the 1st in Riyadh belongs to the new month (`seasonOf()`, `rating.ts`).
- Every account has a rating per **(mode, season)**: each mode and "all modes" (`*`), each month and "all time". All
  four start at 1,000 and each game moves all four.
- **All time is the best season, never a sum**: the all-time rating is the highest season rating the account has
  reached (per mode, and over all modes). Its games and wins stay running totals, which is what placement and the
  board minimum read (`writes()` in `server/src/ratings.ts`, line 49; `rateAll()`, line 139).

<!-- fig: diagrams/rating-rows | The four ratings one game moves -->
```mermaid
flowchart LR
  G["One rated game<br/>mode: shadows, ended 2026-12-09"] --> A["(shadows, 2026-12)"]
  G --> B["(all modes, 2026-12)"]
  G --> C["(shadows, all time)"]
  G --> D["(all modes, all time)"]
  A -. "all time rating = MAX of the season ratings" .-> C
  B -. "all time rating = MAX of the season ratings" .-> D
```
*Drawn from: `server/src/ratings.ts` `writes()` and migration `server/migrations/0017_ratings.sql` (`ratings` keyed by
`uid, mode, season`).*

## 3.6 Boards, best per role and titles

| Board | Who shows | Ordered by | Source |
| --- | --- | --- | --- |
| Rating board (global or friends; this season or all time; any mode or all modes) | 10+ rated games, "Show me on the board" on, not banned | Rating, then games | `GET /v1/ranks` |
| Best per role | 10+ games in that role | Average performance points, then win rate | `GET /v1/ranks/roles` |
| A player's best role (profile) | 5+ games in that role | Average performance points, then win rate | `GET /v1/ranks/player/:uid` |
| Titles in the bell: Best player, Best Mafia, Best Detective, Best Doctor | as the boards above (the Mafia with a power count as Mafia) | Top of the board; a holder only tied keeps the title | `ratingTitles()` |

*Drawn from: `server/src/ratings.ts` lines 160–243 and `RATING.boardGames`, `bestRoleGames`, `bestPlayerGames`.*

## 3.7 What is rated, and what is not

| Game | Performance points and MVP | Points rating | Older stats and leaderboard (`stats.ts`) |
| --- | --- | --- | --- |
| Online | yes | yes, as it ends (chapter 8) | yes |
| Wi-Fi, approved into online history | yes | no | yes |
| Wi-Fi, not sent or not approved | yes, on the phones | no | no |
| Offline (one phone) | yes, on the phone | no | no, never logged |
| Old app, imported by the admin | no (no records) | no | yes, once every name is marked real |

A host can mark an online game "doesn't count": its rating changes are taken back at once, and put back if it counts
again (`syncRating()`, chapter 8).
