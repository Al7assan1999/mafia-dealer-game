# Sprint 22 research: fair ranking, fair "best role", a fair MVP

Research only: no code, no database records. It feeds the Sprint 22 PRD. His rulings are at the end: T1 "how good", T2–T10 as suggested (2026-11-29).

## The complaints
1. **Best Mafia:** a player who won 3 of 3 as Mafia (100%) beats one who won 15 of 25 (60%).
2. **The ranking:** once you have 3 games, only the win rate counts. 4 of 5 (80%) beats 40 of 70 (57%).
3. **The MVP** often isn't the player who did the most.

## How it works today
| Stat | Rule |
|---|---|
| Overall board | 3 games to qualify, then raw win rate (ties: wins, then games) |
| Title "Best Mafia" | 2 Mafia games and 1 win, then raw Mafia win rate |
| Profile "best role" | 2 games in the role, then raw win rate |
| Titles for the Detective, the Doctor, "killed first" | Counts (most Mafia caught, most saves, most often killed first). These are already fair |
| MVP | A Jester, Serial Killer or Lovers win: that player. **A Mafia win: the lowest-seated living Mafia.** A town win: the Detective with the most catches, else the Doctor with the most saves, else the Bodyguard, else a Hunter who shot a Mafia, **else the lowest-seated survivor**. Ties go to seat order |

The MVP's real faults are seat order and the role you were dealt: a Citizen can only be MVP by surviving, and nothing they did counts.

## [Brad · Market] What he found
His sources are real for the rating methods and thin for other party games. He found no rating complaint threads for any Mafia app, in English or Arabic.

**Methods, worked on your friends' cases** (David re-checked the arithmetic):

| Method | A: Mafia 3/3 | B: Mafia 15/25 | C: 4/5 | D: 40/70 | Friends can follow it? |
|---|---|---|---|---|---|
| Raw rate (today) | 100% | 60% | 80% | 57% | Yes, but unfair at few games |
| Wilson lower bound (Reddit's "best" sort) | 44% | 41% | 38% | 45% | Hard. And A still beats B |
| **Bayesian average** ("everyone starts with N average games", as IMDb's Top 250) | 50% (Mafia average 35%, 10 games) | **53%** | see Ben's find | see Ben's find | **Yes** |
| Elo, Glicko-2, TrueSkill, OpenSkill | – | – | – | – | No. A hidden "1487" means nothing at a table, and there's no evidence they fit hidden-role games |

- **Fair across sides:** "wins above expected". A win is worth 1 minus the side's usual win rate, and a loss costs the usual rate. A Mafia win (usually ~35%) is worth more than a town win (usually ~65–70%). Brad found no Mafia app doing it; it's the same idea as Elo.
- **Other games:** the big ones (Wolvesville, Town of Salem) mostly show **counts, levels and achievements** rather than rates (partly GUESS). Town of Salem's ranked mode exists but is little played.
- **MVP:** he proposes **points from what the game already records**, shown on the end screen ("Detective: caught 2 Mafia, +6"), so that a Citizen can earn points by voting right. He rejects a player vote: a popularity contest in a small group, and one more screen every game.

## [Ben · BA] The proposal

### 1. Ranking: a Bayesian average, with the real average
**Ben's own find, which changes Brad's numbers:** Brad's "average" of 50% is wrong for your tables.
- Most seats are town (about 3 in 4), and the town wins most games (about 70% in your Sniper and Classic games so far).
- So the average player wins about **60%** of their games, not 50%.

With 20 average games added at 60%:

| Player | Raw | Adjusted | Reading |
|---|---|---|---|
| C: 4 of 5 | 80% | **64%** | Above average, but only 5 games: "Provisional" |
| D: 40 of 70 | 57% | **58%** | A long record, **slightly below average** |

- So C still ranks above D, and that is arguably right: D's 57% is below what an average player gets.
- The adjustment stops a short streak from topping the board, but it doesn't reward games played for their own sake.
- If your friends mean **"playing more should count"**, that is a different measure. That's question T1.

**The roles you were dealt.** A player dealt Mafia more often wins less, through no fault of their own.
- Over many games the deals even out.
- Over 20 games they don't. A role-adjusted rate fixes that: "how much you beat the odds of the roles you were dealt". It's fairer, but harder to explain (T2).

### 2. Best role: the same adjustment, per role, plus a minimum
- Add 10 average games for that role, using the role's own average from your games (the Mafia's is about 35% today; the server works it out, so it updates as you play).
- At least **5 games in the role** to hold "Best X" or show it as your best role.

| | Raw | Adjusted (Mafia average 35%, 10 games) | Eligible |
|---|---|---|---|
| A: Mafia 3 of 3 | 100% | 50% | No (under 5 Mafia games) |
| B: Mafia 15 of 25 | 60% | **53%** | Yes: "Best Mafia: B, 15 of 25" |

- A at 5 of 5 would score 57% and pass B. Five wins in a row as Mafia is rare (about 1 in 200 at 35%), so Ben thinks that's earned.

### 3. MVP: points from the game's own record, from the winning side
Only players on the winning side can be MVP (as today). Each player's points come from what the engine already records:

| What they did | Points |
|---|---|
| Detective: checked a real Mafia (a framed Citizen doesn't count) | +3 |
| Doctor saved the night's target; Bodyguard covered one | +3 |
| Sniper or Hunter shot a Mafia | +3 |
| Sniper or Hunter shot a town player | −3 |
| Voted for a Mafia who was voted out | +2 |
| Voted for a town player who was voted out | −1 |
| Mafia: voted for the night's kill and it landed | +2 |
| Mayor revealed and the town won | +1 |
| Alive at the end | +1 |

- **Ties:** the most points, then the fewest wrong votes, then the one who survived longest, and only then seat order.
- **The Serial Killer and the Jester** keep the MVP (their win is theirs alone). **The Lovers:** the one of the two with more points.
- **A draw:** no MVP (as today).
- **The end screen** says why: "MVP: Sara · Detective · caught 2 Mafia (+6), voted out 1 Mafia (+2)".

**Ben's edge cases**
- **E1.** Who voted for whom isn't in the game's log (it keeps only the counts). It is in the saved game's list of actions, which online and Wi-Fi games keep. Pass-and-play "decide together" games, and older games saved without that list, have no vote points; the rest still count.
- **E2.** With a Framer, the Detective's "Mafia" read on a framed Citizen is wrong: no points (it may cost the town a vote).
- **E3.** A Doctor who saves themselves still saved the night's target: +3.
- **E4.** A Bodyguard who dies covering someone still gets +3.
- **E5.** A Mafia removed by the host: their points stand, but they can't be MVP (they weren't at the table at the end).
- **E6.** Points are worked out from the saved game, so **old games' MVPs change in History** when this ships (T8).
- **E7.** Changing the ranking moves the **titles**. Today every title someone loses sends a bell note. Switching methods would send a wave of "you lost a title" notes for nothing (T9).
- **E8.** A town win where nobody scored (no checks, saves or right votes): the longest survivor, then seat order.

### 4. What players see
- Wins and games next to every rate: "64% · 4 of 5".
- A **"Provisional"** badge under 10 games, listed below the ranked players.
- One line on the stats screen: "Everyone starts with 20 average games, so a short streak doesn't beat a long record."
- The count titles (most saves, most Mafia caught, killed first) stay as they are.

## Your questions
| # | Question | Ben's suggestion (T2–T10 ruled as suggested, 2026-11-29) |
|---|---|---|
| **T1** | What should the ranking measure: **how good you are** (an adjusted win rate, so a long below-average record stays below), or **how much you've achieved** (total wins above expected, so playing well more often ranks higher)? | **Ruled 2026-11-29: how good (adjusted rate)** |
| **T2** | Adjust for the roles you were dealt (fairer, harder to explain), or a plain adjusted win rate? | Plain first; the role-adjusted rate as a second column |
| **T3** | How many average games to add: 20 for the ranking and 10 per role? | Yes |
| **T4** | The average: worked out from your own games (it moves as you play), or fixed numbers? | From your games |
| **T5** | Minimums: 5 games to be ranked, "Provisional" under 10; 5 games in a role for "Best X"? | Yes |
| **T6** | MVP by points (the table above), a player vote at the end, or points choosing 3 finalists the table votes on? | Points |
| **T7** | The points table: as above, or changes? | As above; judge it in a playtest |
| **T8** | Old games' MVPs in History: recomputed with the new rule, or kept as they were? | Recomputed (one rule everywhere) |
| **T9** | The switch moves titles: quietly, with no "you lost a title" notes? | Quietly, once |
| **T10** | Show each player's MVP points on the end screen, or only the MVP's reason? | Only the MVP's reason |

## Sources (Brad)
- Wilson lower bound: https://www.evanmiller.org/how-not-to-sort-by-average-rating.html
- OpenSkill (team ratings): https://pypi.org/project/openskill/5.1.0/ and https://jmlr2020.csail.mit.edu/papers/volume12/weng11a/weng11a.pdf
- TrueSkill vs OpenSkill on Overwatch: https://arxiv.org/abs/2401.05451
- Town of Salem ranked (opinion): https://gamepretty.com/?p=3826, https://backloggd.com/u/PlootoniusBrown/
- Town of Salem end screen: https://town-of-salem.fandom.com/wiki/End_Game_Screen
- Wolvesville achievements: https://steamcommunity.com/stats/2502760/achievements
- GUESS (not verified): IMDb's formula; the MVP weights; the 20/10 game values; how esports games pick an MVP.
