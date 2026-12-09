# Mafia Dealer: the guide

How the game works (business logic) and how the app is built (technical architecture), with every diagram drawn from
the code it describes. Each figure says which files it was drawn from.

| Format | Where |
| --- | --- |
| PDF, business | [pdf/Mafia-Dealer-Business-Guide.pdf](pdf/Mafia-Dealer-Business-Guide.pdf) |
| PDF, technical | [pdf/Mafia-Dealer-Technical-Guide.pdf](pdf/Mafia-Dealer-Technical-Guide.pdf) |
| Markdown chapters | below (GitHub draws the diagrams) |
| Diagrams (structure), SVG + PNG | [diagrams/](diagrams/) |
| Flows (step by step), SVG + PNG | [flows/](flows/) |
| Charts (from the engine's values), SVG + PNG | [charts/](charts/) |

## Business

1. [The game: roles, phases and how a game is won](business/01-game-rules.md)
2. [Modes and decks](business/02-modes-and-decks.md)
3. [MVP, performance points and the points rating](business/03-mvp-and-rating.md)
4. [Accounts, friends, history and the old app](business/04-social-and-history.md)

## Technical

5. [Architecture](technical/05-architecture.md)
6. [Rooms, sockets and the three ways to play](technical/06-play-transports.md)
7. [The database (D1)](technical/07-data-model.md)
8. [How ratings are written](technical/08-rating-pipeline.md)
9. [Building, deploying and releasing](technical/09-delivery.md)

## All figures

<!-- gen:figures -->
| Figure | Kind | Chapter | Files |
| --- | --- | --- | --- |
| The roles and their sides | diagrams | [1. The game: roles, phases and how a game is won](business/01-game-rules.md) | [svg](diagrams/role-sides.svg) · [png](diagrams/role-sides.png) |
| Game phases (the engine's state machine) | flows | [1. The game: roles, phases and how a game is won](business/01-game-rules.md) | [svg](flows/game-phases.svg) · [png](flows/game-phases.png) |
| How the engine settles a night | flows | [1. The game: roles, phases and how a game is won](business/01-game-rules.md) | [svg](flows/night-resolution.svg) · [png](flows/night-resolution.png) |
| The day vote and the verdict | flows | [1. The game: roles, phases and how a game is won](business/01-game-rules.md) | [svg](flows/day-vote.svg) · [png](flows/day-vote.png) |
| The win check (winnerOf) | flows | [1. The game: roles, phases and how a game is won](business/01-game-rules.md) | [svg](flows/win-check.svg) · [png](flows/win-check.png) |
| Dealing a game (createGame) | flows | [2. Modes and decks](business/02-modes-and-decks.md) | [svg](flows/deal.svg) · [png](flows/deal.png) |
| Mafia count per mode | charts | [2. Modes and decks](business/02-modes-and-decks.md) | [svg](charts/mafia-range.svg) · [png](charts/mafia-range.png) |
| Special roles per mode | charts | [2. Modes and decks](business/02-modes-and-decks.md) | [svg](charts/roles-per-mode.svg) · [png](charts/roles-per-mode.png) |
| Choosing the MVP (mvp) | flows | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](flows/mvp.svg) · [png](flows/mvp.png) |
| One seat's rating change (ratingChange) | flows | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](flows/rating-change.svg) · [png](flows/rating-change.png) |
| The four ratings one game moves | diagrams | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](diagrams/rating-rows.svg) · [png](diagrams/rating-rows.png) |
| Performance points | charts | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](charts/perf.svg) · [png](charts/perf.png) |
| Win and loss points per role | charts | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](charts/base.svg) · [png](charts/base.png) |
| Lobby size multiplier | charts | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](charts/size.svg) · [png](charts/size.png) |
| Tiers | charts | [3. MVP, performance points and the points rating](business/03-mvp-and-rating.md) | [svg](charts/tiers.svg) · [png](charts/tiers.png) |
| Signing in | flows | [4. Accounts, friends, history and the old app](business/04-social-and-history.md) | [svg](flows/sign-in.svg) · [png](flows/sign-in.png) |
| Friends, invites and join requests | flows | [4. Accounts, friends, history and the old app](business/04-social-and-history.md) | [svg](flows/friends.svg) · [png](flows/friends.png) |
| How a notification reaches a player | flows | [4. Accounts, friends, history and the old app](business/04-social-and-history.md) | [svg](flows/notify.svg) · [png](flows/notify.png) |
| A Wi-Fi game asks to join online history | flows | [4. Accounts, friends, history and the old app](business/04-social-and-history.md) | [svg](flows/wifi-approval.svg) · [png](flows/wifi-approval.png) |
| Importing the old app's games | flows | [4. Accounts, friends, history and the old app](business/04-social-and-history.md) | [svg](flows/old-import.svg) · [png](flows/old-import.png) |
| The system and what it talks to | diagrams | [5. Architecture](technical/05-architecture.md) | [svg](diagrams/system.svg) · [png](diagrams/system.png) |
| Packages and who uses whom | diagrams | [5. Architecture](technical/05-architecture.md) | [svg](diagrams/monorepo.svg) · [png](diagrams/monorepo.png) |
| How the two engines are kept equal | flows | [5. Architecture](technical/05-architecture.md) | [svg](flows/engine-parity.svg) · [png](flows/engine-parity.png) |
| The app's layers | diagrams | [5. Architecture](technical/05-architecture.md) | [svg](diagrams/app-layers.svg) · [png](diagrams/app-layers.png) |
| Creating and joining an online room | flows | [6. Rooms, sockets and the three ways to play](technical/06-play-transports.md) | [svg](flows/room-join.svg) · [png](flows/room-join.png) |
| A move in an online game | flows | [6. Rooms, sockets and the three ways to play](technical/06-play-transports.md) | [svg](flows/room-move.svg) · [png](flows/room-move.png) |
| The room's alarm and reconnects | flows | [6. Rooms, sockets and the three ways to play](technical/06-play-transports.md) | [svg](flows/room-alarm.svg) · [png](flows/room-alarm.png) |
| Accounts, sessions, friends, the bell, safety | diagrams | [7. The database (D1)](technical/07-data-model.md) | [svg](diagrams/er-accounts.svg) · [png](diagrams/er-accounts.png) |
| Games, Wi-Fi requests, the old app, totals and ratings | diagrams | [7. The database (D1)](technical/07-data-model.md) | [svg](diagrams/er-games.svg) · [png](diagrams/er-games.png) |
| rateGame: one game, rated once | flows | [8. How ratings are written](technical/08-rating-pipeline.md) | [svg](flows/rate-game.svg) · [png](flows/rate-game.png) |
| syncRating: the host's 'counts' mark | flows | [8. How ratings are written](technical/08-rating-pipeline.md) | [svg](flows/sync-rating.svg) · [png](flows/sync-rating.png) |
| The recalculation (server/scripts/ratings.ts) | flows | [8. How ratings are written](technical/08-rating-pipeline.md) | [svg](flows/recalc.svg) · [png](flows/recalc.png) |
| CI on every push | flows | [9. Building, deploying and releasing](technical/09-delivery.md) | [svg](flows/ci.svg) · [png](flows/ci.png) |
| The Release workflow | flows | [9. Building, deploying and releasing](technical/09-delivery.md) | [svg](flows/release.svg) · [png](flows/release.png) |
| GitHub build vs Play build | diagrams | [9. Building, deploying and releasing](technical/09-delivery.md) | [svg](diagrams/release-channels.svg) · [png](diagrams/release-channels.png) |
<!-- /gen -->

## Rebuilding

Tables, charts, images and PDFs are generated. After a change to the code or to a chapter:

```powershell
cd docs/guide; npm install; npm run build
```

`build.mjs` imports the engine (`packages/engine/src`) directly, so the tables and charts can't drift from the rules;
it fills the `<!-- gen:… -->` blocks in the chapters, renders every Mermaid figure to `diagrams/` or `flows/`, draws the
charts, and prints both PDFs with the installed Microsoft Edge (no browser download).
