# 2. Modes and decks

A **mode** is a fixed set of roles picked with one tap (`Mode`, `packages/engine/src/types.ts`). In Classic the table
picks how many Mafia and whether there is a Detective; every other mode deals its roles by the number of players.
Games take 4 to 20 players (`MIN_PLAYERS`, `MAX_PLAYERS`, `packages/engine/src/setup.ts`).

## 2.1 The nine modes

<!-- gen:modes -->
| Mode | Fewest players | What it deals | Roles it can add | Mafia with a power |
| --- | --- | --- | --- | --- |
| **Classic** | 4 | The table picks the Mafia count and whether there is a Detective. | — | Godfather |
| **Sniper** | 6 | Adds the Sniper (the Bodyguard is an option). | Sniper | Godfather |
| **Jester** | 6 | Adds the Jester (the Bodyguard is an option). | Jester | Godfather |
| **Bodyguard** | 6 | Adds the Bodyguard. | Bodyguard | Godfather |
| **All roles** | 9 | Every role, more of them as the table grows. | Sniper, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer, Cupid | Godfather, Framer, Silencer |
| **Avenger** | 6 | The Hunter (never the Sniper), then the Mayor, the Jester, the Bodyguard. | Jester, Bodyguard, Hunter, Mayor | Godfather |
| **Shadows** | 8 | The Watcher, the Sniper and the Framer. | Sniper, Jester, Bodyguard, Mayor, Watcher | Godfather, Framer |
| **Lovers** | 8 | Cupid and his Lovers. | Sniper, Jester, Bodyguard, Hunter, Mayor, Watcher, Cupid | Godfather |
| **Lone Wolves** | 9 | The Serial Killer and the Bodyguard; the Silencer and the Framer in big games. | Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer | Godfather, Framer, Silencer |
<!-- /gen -->

Rules that hold in every mode (`validateSetup()`, `setup.ts`):
- The Mafia are always at least two fewer than everyone else (`n − 2 × Mafia ≥ 2`).
- Exactly one Doctor; at most one Detective, and only with two or more Mafia (Classic; the other modes add the
  Detective from two Mafia).
- The Sniper and the Hunter are never in the same game.
- Names: 1–18 characters, no two the same (case and spacing ignored).

## 2.2 How a deck is dealt

<!-- fig: flows/deal | Dealing a game (createGame) -->
```mermaid
flowchart TD
  A[Host: names, mode, Mafia count, table rules] --> B["validateSetup<br/>(4–20 players, the mode's minimum, the limits above)"]
  B -->|a problem| X[Setup error shown; nothing dealt]
  B -->|ok| C["modeCounts: the roles this mode deals<br/>for this many players"]
  C --> D[Deck: the roles, then Citizens up to the player count]
  D --> E[Shuffle the deck over the seats]
  E --> F[One Mafia at random is the Godfather]
  F --> G{Mode has a Framer / Silencer<br/>at this size?}
  G -->|yes| H[Another Mafia each, at random]
  G -->|no| I[Game in phase 'deal']
  H --> I
```
*Drawn from: `packages/engine/src/setup.ts` `validateSetup()` (89–101), `modeCounts()` (40–64), `createGame()`
(132–161).*

## 2.3 How many Mafia

Outside Classic and All, the table may choose the Mafia count inside a range that depends on the player count. The
default is the top of the range. The table rules can narrow it: rules that help the town (Reveal roles, Reveal saves,
"Mafia not twice") or help the Mafia (no self-protect, Doctor not twice, no decoy) are scored by `lean()`; a lean of 2
or more removes the higher count, −2 or less the lower one (`mafiaRange()`, `setup.ts` lines 66–84).

<!-- chart: mafia-range -->
![Mafia count per mode by player count](../charts/mafia-range.svg)

*Drawn from: `packages/engine/src/setup.ts` `mafiaRange()` and `recMafia()`; the chart is generated from that code by
`docs/guide/build.mjs`.*

## 2.4 Which roles each mode deals

The tables below are generated from `modeCounts()` with the default Mafia count, so they always match the engine.
"+ Citizens" fill the rest of the seats.

<!-- chart: roles-per-mode -->
![Special roles dealt per mode by player count](../charts/roles-per-mode.svg)

<!-- gen:decks -->
### Classic

The table picks. The setup suggests about one Mafia in four and stops at the limit:

| Players | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Suggested Mafia | 1 | 1 | 2 | 2 | 2 | 2 | 3 | 3 | 3 | 3 | 4 | 4 | 4 | 4 | 5 | 5 | 5 |
| Most Mafia | 1 | 1 | 2 | 2 | 3 | 3 | 4 | 4 | 5 | 5 | 6 | 6 | 7 | 7 | 8 | 8 | 9 |

### Sniper

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 6 | 1–2 (default 2) | Doctor, Detective, Sniper | 1 |
| 7 | 2 | Doctor, Detective, Sniper | 2 |
| 8 | 2 | Doctor, Detective, Sniper | 3 |
| 9 | 2 | Doctor, Detective, Sniper | 4 |
| 10 | 2–3 (default 3) | Doctor, Detective, Sniper | 4 |
| 11 | 2–3 (default 3) | Doctor, Detective, Sniper | 5 |
| 12 | 2–3 (default 3) | Doctor, Detective, Sniper | 6 |
| 13 | 2–3 (default 3) | Doctor, Detective, Sniper | 7 |
| 14 | 3–4 (default 4) | Doctor, Detective, Sniper | 7 |
| 15 | 3–4 (default 4) | Doctor, Detective, Sniper | 8 |
| 16 | 3–4 (default 4) | Doctor, Detective, Sniper | 9 |
| 17 | 3–4 (default 4) | Doctor, Detective, Sniper | 10 |
| 18 | 4–5 (default 5) | Doctor, Detective, Sniper | 10 |
| 19 | 4–5 (default 5) | Doctor, Detective, Sniper | 11 |
| 20 | 4–5 (default 5) | Doctor, Detective, Sniper | 12 |

### Jester

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 6 | 1–2 (default 2) | Doctor, Detective, Jester | 1 |
| 7 | 2 | Doctor, Detective, Jester | 2 |
| 8 | 2 | Doctor, Detective, Jester | 3 |
| 9 | 2 | Doctor, Detective, Jester | 4 |
| 10 | 2–3 (default 3) | Doctor, Detective, Jester | 4 |
| 11 | 2–3 (default 3) | Doctor, Detective, Jester | 5 |
| 12 | 2–3 (default 3) | Doctor, Detective, Jester | 6 |
| 13 | 2–3 (default 3) | Doctor, Detective, Jester | 7 |
| 14 | 3–4 (default 4) | Doctor, Detective, Jester | 7 |
| 15 | 3–4 (default 4) | Doctor, Detective, Jester | 8 |
| 16 | 3–4 (default 4) | Doctor, Detective, Jester | 9 |
| 17 | 3–4 (default 4) | Doctor, Detective, Jester | 10 |
| 18 | 4–5 (default 5) | Doctor, Detective, Jester | 10 |
| 19 | 4–5 (default 5) | Doctor, Detective, Jester | 11 |
| 20 | 4–5 (default 5) | Doctor, Detective, Jester | 12 |

### Bodyguard

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 6 | 1–2 (default 2) | Doctor, Detective, Bodyguard | 1 |
| 7 | 2 | Doctor, Detective, Bodyguard | 2 |
| 8 | 2 | Doctor, Detective, Bodyguard | 3 |
| 9 | 2 | Doctor, Detective, Bodyguard | 4 |
| 10 | 2–3 (default 3) | Doctor, Detective, Bodyguard | 4 |
| 11 | 2–3 (default 3) | Doctor, Detective, Bodyguard | 5 |
| 12 | 2–3 (default 3) | Doctor, Detective, Bodyguard | 6 |
| 13 | 2–3 (default 3) | Doctor, Detective, Bodyguard | 7 |
| 14 | 3–4 (default 4) | Doctor, Detective, Bodyguard | 7 |
| 15 | 3–4 (default 4) | Doctor, Detective, Bodyguard | 8 |
| 16 | 3–4 (default 4) | Doctor, Detective, Bodyguard | 9 |
| 17 | 3–4 (default 4) | Doctor, Detective, Bodyguard | 10 |
| 18 | 4–5 (default 5) | Doctor, Detective, Bodyguard | 10 |
| 19 | 4–5 (default 5) | Doctor, Detective, Bodyguard | 11 |
| 20 | 4–5 (default 5) | Doctor, Detective, Bodyguard | 12 |

### All roles

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 9 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Jester, Bodyguard, Hunter | 2 |
| 10 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Jester, Bodyguard, Hunter | 2 |
| 11 | 3 (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Cupid | 1 |
| 12 | 3 (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Cupid | 2 |
| 13 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer, Cupid | 1 |
| 14 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer, Cupid | 1 |
| 15 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer, Cupid | 2 |
| 16 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer, Cupid | 3 |
| 17 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Serial Killer, Cupid | 4 |
| 18 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Serial Killer, Cupid | 4 |
| 19 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Serial Killer, Cupid | 5 |
| 20 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Serial Killer, Cupid | 6 |

### Avenger

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 6 | 1–2 (default 2) | Doctor, Detective, Hunter | 1 |
| 7 | 2 | Doctor, Detective, Hunter, Mayor | 1 |
| 8 | 2 | Doctor, Detective, Hunter, Mayor | 2 |
| 9 | 2 | Doctor, Detective, Jester, Hunter, Mayor | 2 |
| 10 | 2–3 (default 3) | Doctor, Detective, Jester, Hunter, Mayor | 2 |
| 11 | 2–3 (default 3) | Doctor, Detective, Jester, Hunter, Mayor | 3 |
| 12 | 2–3 (default 3) | Doctor, Detective, Jester, Hunter, Mayor | 4 |
| 13 | 2–3 (default 3) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 4 |
| 14 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 4 |
| 15 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 5 |
| 16 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 6 |
| 17 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 7 |
| 18 | 4–5 (default 5) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 7 |
| 19 | 4–5 (default 5) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 8 |
| 20 | 4–5 (default 5) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor | 9 |

### Shadows

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 8 | 2 (incl. Framer) | Doctor, Detective, Sniper, Watcher | 2 |
| 9 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Sniper, Jester, Watcher | 2 |
| 10 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Sniper, Jester, Watcher | 2 |
| 11 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Sniper, Jester, Mayor, Watcher | 2 |
| 12 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Sniper, Jester, Mayor, Watcher | 3 |
| 13 | 2–3 (default 3) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 3 |
| 14 | 3–4 (default 4) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 3 |
| 15 | 3–4 (default 4) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 4 |
| 16 | 3–4 (default 4) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 5 |
| 17 | 3–4 (default 4) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 6 |
| 18 | 4–5 (default 5) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 6 |
| 19 | 4–5 (default 5) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 7 |
| 20 | 4–5 (default 5) (incl. Framer) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher | 8 |

### Lovers

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 8 | 2 | Doctor, Detective, Cupid | 3 |
| 9 | 2–3 (default 3) | Doctor, Detective, Jester, Hunter, Cupid | 2 |
| 10 | 2–3 (default 3) | Doctor, Detective, Jester, Hunter, Cupid | 2 |
| 11 | 3 | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Cupid | 1 |
| 12 | 3 | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Cupid | 2 |
| 13 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Cupid | 2 |
| 14 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Cupid | 2 |
| 15 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Cupid | 3 |
| 16 | 3–4 (default 4) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Cupid | 4 |
| 17 | 4–5 (default 5) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Cupid | 5 |
| 18 | 4–5 (default 5) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Cupid | 5 |
| 19 | 4–5 (default 5) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Cupid | 6 |
| 20 | 4–5 (default 5) | Doctor, Detective, Sniper, Jester, Bodyguard, Mayor, Watcher, Cupid | 7 |

### Lone Wolves

| Players | Mafia (one is the Godfather) | Other roles | Citizens |
| --- | --- | --- | --- |
| 9 | 2 | Doctor, Detective, Bodyguard, Serial Killer | 3 |
| 10 | 2 | Doctor, Detective, Bodyguard, Serial Killer | 4 |
| 11 | 3 (incl. Silencer) | Doctor, Detective, Jester, Bodyguard, Watcher, Serial Killer | 2 |
| 12 | 3 (incl. Silencer) | Doctor, Detective, Jester, Bodyguard, Watcher, Serial Killer | 3 |
| 13 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Mayor, Watcher, Serial Killer | 3 |
| 14 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Mayor, Watcher, Serial Killer | 3 |
| 15 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Mayor, Watcher, Serial Killer | 4 |
| 16 | 3–4 (default 4) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Mayor, Watcher, Serial Killer | 5 |
| 17 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer | 5 |
| 18 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer | 5 |
| 19 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer | 6 |
| 20 | 4–5 (default 5) (incl. Framer, Silencer) | Doctor, Detective, Jester, Bodyguard, Hunter, Mayor, Watcher, Serial Killer | 7 |
<!-- /gen -->
