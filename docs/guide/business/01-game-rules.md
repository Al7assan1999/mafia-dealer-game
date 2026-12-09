# 1. The game: roles, phases and how a game is won

Mafia Dealer deals a party game of Mafia: a hidden Mafia team kills by night, the town talks and votes by day, and a
few roles with their own powers or their own win change the balance. The same rules run everywhere: the TypeScript
engine on the server (online games) and its Dart copy on the phones (offline and Wi-Fi games) (chapter 5).

## 1.1 The roles

Twelve roles are dealt (`Role` in `packages/engine/src/types.ts`). Three Mafia members can also have a power of their
own: those three powers are given to Mafia seats, they are not separate cards.

<!-- fig: diagrams/role-sides | The roles and their sides -->
```mermaid
flowchart TB
  subgraph TOWN["Town: wins when no Mafia is left"]
    T1["Citizen · Doctor · Detective<br/>Sniper · Bodyguard · Hunter<br/>Mayor · Watcher · Cupid"]
  end
  subgraph MAFIA["Mafia: win at as many as everyone else"]
    M1["Mafia<br/>one of them is always the Godfather<br/>Framer, Silencer: a Mafia, in some modes"]
  end
  subgraph SOLO["Alone"]
    J["Jester<br/>wins if voted out by day"]
    SK["Serial Killer<br/>wins when he is the last one,<br/>or one of two with no Mafia"]
  end
  L(["Lovers: Cupid's couple, if from different sides,<br/>win as the last two alive"])
  T1 -. "Cupid links two players on night 1" .-> L
```
*Drawn from: `packages/engine/src/types.ts` (`Role`, `Winner`), `packages/engine/src/rating.ts` `winners()`,
`packages/engine/src/game.ts` `sideOf()`.*

| Role | Side | At night | Notes |
| --- | --- | --- | --- |
| Mafia | Mafia | Votes for the night's kill with the other Mafia | May skip the kill once a game ("skip" rule); can't pick a teammate |
| Godfather | Mafia | As the Mafia; **his pick breaks a tied Mafia vote** | One Mafia at random, every game (`sheikh` in the code). A Detective's check on him reads *not Mafia* |
| Framer | Mafia | Also frames one non-Mafia: a Detective who checks that player tonight reads *Mafia* | Shadows; Lone Wolves 13+; All 9+ |
| Silencer | Mafia | Also silences one player (not himself, not the same player twice in a row) | The silenced player can't vote the next day. Lone Wolves 11+; All 11+ |
| Citizen | Town | Nothing (with the *decoy* rule on, taps a player too, which does nothing, so nobody can tell who has a power) | |
| Doctor | Town | Protects one player from the night's kill | Himself only with the *self* rule; never the same player two nights running with the *rep* rule; can't protect a revealed Mayor |
| Detective | Town | Checks one player: Mafia or not | Never the same player twice |
| Sniper | Town | One bullet for the whole game, not on night 1 | Nothing stops it but a Bodyguard; a spent bullet makes him a Citizen |
| Bodyguard | Town | Guards one player (not himself, not the same twice in a row) | Takes a Mafia kill, a shot or a Serial Killer kill aimed at that player; the Doctor can still save him |
| Hunter | Town | Nothing | When he dies (night or day) he shoots one player or holds fire |
| Mayor | Town | Nothing (in pass-and-play he can choose to be revealed in the morning) | Once revealed his vote counts twice and the Doctor can't protect him |
| Watcher | Town | Watches one player | Learns who visited that player that night |
| Cupid | Town | Night 1 only: links two players as Lovers | If one Lover dies the other dies too ("broken heart"); each Lover learns the other and their side |
| Jester | Alone | Nothing | Wins alone when the day vote puts him out |
| Serial Killer | Alone | Kills one player | The Bodyguard covers and the Doctor saves, as for the Mafia's kill |

*Drawn from: `packages/engine/src/game.ts` `nightOptions()` (lines 9–46), `resolveNight()` (125–233), `verdict()` and
`tally()` (235–264); `packages/engine/src/setup.ts` `hasFramer()`, `hasSilencer()`, `createGame()`.*

## 1.2 The phases of a game

A game is a state machine: `apply(state, action)` returns the next state and the events to narrate. The phases are
`deal → night → morning → day → vote → verdict → night …` until a win sends the game to `end`.

<!-- fig: flows/game-phases | Game phases (the engine's state machine) -->
```mermaid
stateDiagram-v2
  [*] --> deal: createGame (roles shuffled, Godfather picked)
  deal --> night: begin
  night --> morning: everyone alive acted<br/>(or night timer / host "Continue anyway")
  night --> end: the night's deaths decide the game
  morning --> day: startDay (discussion timer)
  day --> vote: startVote
  day --> verdict: decide (one phone: the table decides together)
  vote --> verdict: everyone voted<br/>(or vote timer: the rest abstain)
  vote --> end: the vote decides the game
  verdict --> night: nextNight (day + 1)
  end --> [*]
  note right of morning
    A Hunter who just died aims first:
    startDay / nextNight wait for his shot.
    A Mayor may reveal in the morning or the day.
  end note
```
*Drawn from: `packages/engine/src/types.ts` (`Phase`), `packages/engine/src/game.ts` `apply()` (lines 271–404).
The host can also remove a player in any phase but `deal` and `end`; that counts as an elimination and can end the
game at once (`case 'remove'`).*

## 1.3 How a night is settled

Everyone alive acts (a Citizen just taps "done"), then the whole night is settled at once: nobody's action depends on
the order phones tapped in.

<!-- fig: flows/night-resolution | How the engine settles a night -->
```mermaid
flowchart TD
  A[Every living player has acted] --> B{Mafia votes<br/>among the living Mafia}
  B -->|one pick has the most votes| T[Mafia target]
  B -->|tie| G{Did the Godfather pick?}
  G -->|yes| T
  G -->|no| LS[Pick of the lowest seat<br/>that voted for a tied pick] --> T
  B -->|most votes for 'skip'| SKIP[No kill, skip used up]
  T --> BG1{Is the target guarded<br/>by a Bodyguard?}
  SN[Sniper's shot, if any] --> BG2{Guarded?}
  SK[Serial Killer's pick, if any] --> BG3{Guarded?}
  BG1 -->|yes| V1[The Bodyguard is the victim]
  BG1 -->|no| V1b[The target is the victim]
  BG2 -->|yes| V2[The Bodyguard is shot]
  BG2 -->|no| V2b[The target is shot]
  BG3 -->|yes| V3[The Bodyguard is the SK's victim]
  BG3 -->|no| V3b[The target is the SK's victim]
  V1 & V1b --> DOC1{Doctor protected<br/>the victim?}
  V3 & V3b --> DOC3{Doctor protected<br/>the victim?}
  DOC1 -->|yes| SAVED[Saved]
  DOC1 -->|no| DIE
  DOC3 -->|yes| SAVED
  DOC3 -->|no| DIE
  V2 & V2b -->|a shot is never saved| DIE[Dies]
  DIE --> HB[A dead Lover takes the other Lover]
  HB --> INFO["Also settled in the same moment:<br/>Cupid's link on night 1, the Framer's frame and what each check reads,<br/>the Silencer's pick, what the Watcher saw"]
  INFO --> M[Morning names the dead in seat order<br/>a Hunter among them aims first]
  M --> W{Win check}
```
*Drawn from: `packages/engine/src/game.ts` `resolveNight()` (lines 125–233). A tie with no Godfather in the game
(records from before 1.0.0) is a random pick, or no kill with the `tieSkip` rule (lines 133–143).*

## 1.4 The day vote

During the day the host starts a vote (open or secret). Each living player votes for a living player or for "no one",
or abstains when the vote timer runs out. A revealed Mayor's vote counts twice; a silenced player abstains from the
start. The player with the most votes is out; **any tie means nobody is out**; "no one" on top means nobody is out
(with the *skipVote* rule off, "no one" votes don't count). A Jester voted out wins at once.

<!-- fig: flows/day-vote | The day vote and the verdict -->
```mermaid
flowchart TD
  S[Host: Start vote] --> SIL[The silenced player abstains]
  SIL --> V[Each living player votes<br/>a player, 'no one', or abstains on time-out]
  V --> C[Count: a revealed Mayor counts 2]
  C --> E{Any counted votes?}
  E -->|no| SK[Nobody out: skipped]
  E -->|yes| TOP{Top of the count}
  TOP -->|tie| TIE[Nobody out: tie]
  TOP -->|'no one'| SK
  TOP -->|one player| OUT[That player is out]
  OUT --> J{Was it the Jester?}
  J -->|yes| JW[The Jester wins]
  J -->|no| HB[A Lover takes the other;<br/>a Hunter aims]
  HB --> W{Win check}
  SK --> N[Verdict, then the next night]
  TIE --> N
  W -->|no winner| N
```
*Drawn from: `packages/engine/src/game.ts` `tally()` (255–264), `verdict()` (235–254), `case 'startVote'` (360–366).*

## 1.5 Who wins

After every death the engine asks `winnerOf()`. A Hunter about to shoot holds back every win except the town's.

<!-- fig: flows/win-check | The win check (winnerOf) -->
```mermaid
flowchart TD
  A[After any death] --> Z{Anyone alive?}
  Z -->|no| DRAW[Draw]
  Z -->|yes| LV{Exactly two alive,<br/>both Lovers, different sides?}
  LV -->|yes| LOVERS[The Lovers win]
  LV -->|no| K{Serial Killer alive?}
  K -->|yes| KA{Only Serial Killers alive?}
  KA -->|yes| KILLER[The Serial Killer wins]
  KA -->|no| K2{Two alive?}
  K2 -->|"yes, one is Mafia"| DRAW
  K2 -->|"yes, no Mafia"| KILLER
  K2 -->|no| GO[Game goes on]
  K -->|no| MZ{Mafia alive?}
  MZ -->|none| TOWN[The town wins]
  MZ -->|"as many as everyone else, or more"| MAFIA[The Mafia win]
  MZ -->|fewer| GO
```
*Drawn from: `packages/engine/src/game.ts` `winnerOf()` (lines 78–84) and `checkWin()` (118–123); the Jester's win is
forced in `verdict()` (line 252).*

## 1.6 Table rules

The host picks the table rules before dealing; they are frozen into the game (`Rules` in `types.ts`, defaults in
`DEFAULT_RULES`, `setup.ts`).

<!-- gen:rules -->
| Rule | What it does | Default |
| --- | --- | --- |
| `skip` | The Mafia may skip their kill once a game | on |
| `norep` | The Mafia can't target the same player two nights running | off |
| `saverev` | Reveal saves: the morning names who the Doctor saved | off |
| `decoy` | Citizens tap a player at night too (it does nothing), so nobody can tell powers by who taps | on |
| `self` | The Doctor may protect himself | on |
| `rep` | The Doctor can't protect the same player two nights running | off |
| `reveal` | Reveal roles: an eliminated player's role is shown | off |
| `timer` | Discussion timer (seconds) | 180 |
| `nightT` | Night timer (seconds, 0 = none): unfinished turns are skipped | 0 |
| `ghost` | Dead players see every role | off |
| `skipVote` | "No one" votes count (off: the most-voted player is out) | on |
| `tieSkip` | A tied Mafia vote with no Godfather pick kills nobody (old records only) | on |
| `voteT` | Vote timer (seconds, 0 = none): who hasn't voted abstains | 60 in a new online or Wi-Fi room |

Night timer choices: 0, 30, 45, 60, 90, 120, 180 s. Vote timer choices: 0, 30, 60, 90, 120 s.
<!-- /gen -->

Two presets set several rules at once: **Classic** (how the group plays) and **Beginner** (Reveal roles and Reveal
saves on, no Mafia skip, a 4-minute discussion) (`PRESETS`, `setup.ts`).
