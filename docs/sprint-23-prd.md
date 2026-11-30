# Sprint 23 PRD: All gets every role (1.6.0)

**[Ben · BA]** Inputs:
- Part B of `docs/sprint-22-prd.md` (moved here by R1), with its questions R2–R5 still open.
- The code as it is on `b7a1a94` (I re-checked every "as today" claim against `packages/engine/src/game.ts` and `setup.ts`).
- Brad's research (below, marked as his).

- His two points of 2026-11-29 (added to this sprint on his "yes, add both"): the vote that never ends, and the last
  three (Mafia, Citizen, Jester). Part C.

**Build: on Opus** (by the main session), because Part C's vote timer wakes the room (room timing, and what Cloudflare
bills). Parts B and the screens could go to `david`, but splitting one sprint between two builders costs more in
hand-over than it saves, so the main session builds all of it.

Your questions are at the end (Q1–Q15).

## What All is today
- 9+ players: the Sniper, the Jester and the Bodyguard, with about one Mafia in four (`recMafia`, no choice).
- The setup screen shows each role's count, so players see the deck before the deal.
- The old app had no modes, so there is no old-app behaviour to keep here.

## B1. The new All table
Never the Sniper with the Hunter. **Bold** = the default count. The lean narrows the range, as in the other modes.

| Players | Mafia | Their powers | Town | Neutral | Plain Citizens (default count) |
|---|---|---|---|---|---|
| 9–10 | 2 or **3** | the Godfather and the Framer (+ a plain Mafia at 3) | Doctor, Detective, Bodyguard, **Hunter** | Jester | 1–2 |
| 11–12 | **3** | + the **Silencer** | + Mayor, **Cupid** | Jester | 1–2 |
| 13–16 | 3 or **4** | the three | + Watcher | Jester, **Serial Killer** | 0–3 |
| 17–20 | 4 or **5** | the three | the **Sniper** instead of the Hunter | Jester, Serial Killer | 3–6 |

- These are the Lovers mode's Mafia bands, already in both engines.
- **A full table at 13 with 4 Mafia:** no plain Citizen. Brad: nobody publishes a "right" share of plain villagers, but
  with none left, "I'm just a Citizen" is never believable, which helps the Mafia (Q3).
- **[Ben] What players lose:** today's All has the Sniper from 9. With this table, 9–16 players get the Hunter instead.
  A group that plays All for the Sniper loses it below 17 (Q5).

## B2. Where the Serial Killer meets Cupid (13+), the first time in any mode
| # | Case | Today's engine | Suggestion |
|---|---|---|---|
| E-B1 | A lover's partner is the Serial Killer: what side does the lover see? | "Town" (the view only knows Mafia / town) | **"Serial Killer"**. Brad: lovers learning the partner's side is the common practice |
| E-B2 | The Serial Killer and a town lover are the last two | **The Serial Killer wins** (the couple check only counts a Mafia + non-Mafia pair as mixed) | **The Lovers win.** Brad: the common rule is a mixed couple wins together as the last two |
| E-B3 | The Serial Killer and a Mafia lover are the last two | The Lovers win (checked) | As today |
| E-B4 | The Serial Killer picks his own lover at night | Allowed; he then dies of a broken heart | As today, and the pick shows "Your lover" |
| E-B5 | A Jester lover and a town lover are the last two, no Mafia | The town wins | As today (it exists in Lovers since 1.4.0) |
| E-B6 | Cupid links a player the host removes before the night ends | Partner told; no broken heart, no couple win | As today |
| E-B7 | A dead Hunter with nobody left to shoot | "Hold fire" or the timer, then the draw | As today (exists in Lone Wolves 17+) |
| E-B8 | The Serial Killer is a lover and his partner is voted out | He dies of a broken heart, then the win check | As today |

The fix for E-B2 is one rule: a couple is "mixed" when the two are on different sides, with the Serial Killer his own
side (the Jester counts as town, so E-B5 stays). No mode before All deals both roles, so no saved game changes.

## B3. Other All cases
| # | Case | Ruling |
|---|---|---|
| E-B9 | The Framer frames the Serial Killer | The Detective reads him "Mafia" that night (a frame works on anyone) |
| E-B10 | The Silencer silences the Serial Killer | He can't vote that day |
| E-B11 | The Watcher watches the Serial Killer's victim | He sees the Serial Killer as a visitor (as in Lone Wolves) |
| E-B12 | A phone older than 1.6.0 in an All lobby (online or Wi-Fi) | All deals only when every phone is on 1.6.0, as Lovers and Lone Wolves did |
| E-B13 | A host on 1.5.0 or older deals All | The old All deck (the build that sent the setup decides, Sprint 21 Q6) |

## B4. Ben's own finds (neither Dev nor QA raised them)
- **E-B14 · The morning says "the Mafia killed" when they didn't. A live bug since 1.3.0.** With one death, the
  morning reads "Last night, the Mafia killed X" unless the game has a Sniper:
  - online and Wi-Fi (`room_play.dart:307`) only the Sniper and All modes say "this player died". So in Shadows,
    Lovers 17+ and Lone Wolves a lone Sniper or Serial Killer kill is called a Mafia kill;
  - pass-and-play (`game_screen.dart:273`) checks for a Sniper in the deck, so only the Serial Killer is wrong there.

  It misleads the town, and it tells the Mafia whose kill landed. New All would add it at 13–16 (the Serial Killer,
  no Sniper). Fix: "this player died" whenever the deck has a Sniper or a Serial Killer, on both screens (app only; Q6).
- **E-B15 · A Jester lover shows as "town" to his partner.** True since 1.4.0 in Lovers. E-B1 adds a third side; should
  the Jester be a fourth (Q7)? It only changes what the screen says, not any saved game.
- **E-B16 · History on an old phone.** A player who played All on 1.6.0 and opens History on a 1.5.0 phone: that phone's
  engine would score E-B2 the old way. The game's winner is saved, so the result shows right; only the MVP's points
  could differ. I suggest we accept it (it is one rare ending, and it goes away when they update).

## Part C. Games that can't stall (his points, 2026-11-29)

### C1. The vote that never ends
**Today:** a vote ends only when every living player has voted. The host's "Continue anyway" skips only players who are
**offline** (`server/src/room.ts:385`). An online player who never votes holds the game until the room closes after
12 hours. This is true online and over Wi-Fi; pass-and-play is not affected (the phone goes hand to hand). There is no
vote timer: Settings has only "Discussion time" (the host's countdown) and "Night timer".

**The rule:**
- A new table rule, **"Vote timer"**: off, 30, 60, 90 or 120 seconds. **Default 60 s** (Q10).
- It starts when the host starts the vote. Every phone shows the seconds left.
- When it runs out, everyone alive who hasn't voted **abstains**, and the vote is counted as usual (ties by the table's
  tie rule). The engine already does exactly this for "Continue anyway" (`skipPending`).
- The server wakes the room for it, as it does for the night timer. Over Wi-Fi the host's phone runs it.
- Pass-and-play: the setting is hidden there (Q11).

**Ben's edge cases:**
| # | Case | Suggestion |
|---|---|---|
| E-V1 | A vote arrives in the same moment the timer runs out | The room handles one message at a time: whichever comes first counts. A vote after the end is refused as a late vote, as today after a vote closes |
| E-V2 | Everyone votes before the timer ends | The vote closes at once, as today; the wake-up finds nothing to do |
| E-V3 | The timer runs out and nobody voted | All abstain: nobody goes out (a skip) and the game goes to night |
| E-V4 | The host's Wi-Fi phone is in the background when it runs out | It runs out when the host's phone wakes; the guests' countdown shows 0 meanwhile. Wi-Fi already needs the host's phone awake |
| E-V5 | A phone on 1.5.0 or older in a room with the Vote timer on | It works: the server (or the Wi-Fi host) runs the timer and the old phone sees the result. It shows no countdown. No gate needed (Q12) |
| E-V6 | A saved game with a timed-out vote, replayed | The time-out is saved as an action (as "Continue anyway" is), so it replays byte-identical in both engines, on old phones too |
| E-V7 | The host pauses or adds time | No: a vote timer can't be paused or extended, so nobody can stall it (unlike Discussion time) |
| E-V8 | A Mayor who revealed, or a silenced player | Unchanged: the Mayor's vote counts double if he votes; a silenced player can't vote and isn't waited for, as today |

**[Danial]:** one more wake-up per vote, the same as the night timer. A game has about 3–6 votes, so it's a handful of
Durable Object requests per game. Far inside the free tier.

### C2. The last three: a Mafia, a Citizen and the Jester
**Today:** not a loop. The day's vote is 1–1 (a tie, nobody out), then the Mafia kill the Citizen at night, and 1 Mafia
against the Jester is a Mafia win. The Citizen's only hope is the Jester's vote, and the Jester loses either way. Games
call this the "kingmaker" spot and keep it. **The rule stays.** Its real danger was the Jester never voting, which C1 ends.

**The line:** at the start of the day, when the Mafia can win at the next night, the day screen says
**"If nobody goes out today, the Mafia can win tonight."** / **"إذا لم يخرج أحد اليوم، قد تفوز المافيا الليلة."**
- "Can win" means: one more kill gives the Mafia as many players as everyone else, and nobody alive can stop the kill
  (no Doctor, no Bodyguard, no Serial Killer alive). It covers more than these three (2 Mafia against 3, and so on).
- **It must not tell anyone what they couldn't already know.** With "Reveal roles" off, the dead's roles are secret, so
  the line would tell the table how many Mafia are left. So it shows **only when "Reveal roles" is on** (Q13).
- Shown to everyone, on every screen (pass-and-play, online, Wi-Fi), not only to the Jester (Q14).

**Ben's edge cases:**
| # | Case | Suggestion |
|---|---|---|
| E-L1 | The Doctor is alive | No line: he may save the target, so the Mafia "can't surely win" |
| E-L2 | The Serial Killer is alive | No line: while he lives, the Mafia can't win (his rule, 1.4.0) |
| E-L3 | A dead Hunter's shot is pending | The line waits for the shot (it may change the count) |
| E-L4 | The table skipped the Mafia's kill earlier ("skip" rule) | Still shown: "can win" is about what they may do, not what they will |
| E-L5 | Lovers are among the last ones | No line when a couple is alive: a heartbreak changes the count, so it isn't sure |

## [BA] proposals (yours to accept or drop)
- **P1 [Brad] The mode's line in the picker:** "Every role in play: no safe guesses." /
  "كل الأدوار في اللعبة، ولا تخمين آمن." (Replaces "Every role: the Sniper, the Jester and the Bodyguard too".)
- **P2 [Brad] The lovers' rule on the lover's card:** "If you two are the last alive, you win together." Brad: it
  stops arguments mid-game. It applies to Lovers too.
- **P3 [Brad] A "Roles in this game" card at the deal**, listing the roles (not who has them). The setup already shows
  the counts to the host, but in online and Wi-Fi games the other players never see it. Brad notes that some games keep
  the list hidden on purpose, so this is a taste call. I suggest **later**: it touches every mode, not just All.

## Acceptance criteria
**S23-1 · The deck**
- AC1: All deals B1's table in both engines, at every count 9–20 and every Mafia count in the range (a test per band).
- AC2: the setup screen, the online lobby and the Wi-Fi lobby show the new All with its Mafia choice; screenshots in
  English and Arabic on a small phone at large text.
- AC3: the 1.6.0 gate (E-B12) on the server and in the Wi-Fi host, with a test each; a 1.5.0 host still deals the old
  deck (E-B13), and an old All record still replays.

**S23-2 · The rules**
- AC1: E-B1–B11 as engine tests in both engines, replayed byte-identical (new fixtures).
- AC2: the role-mix tests (`coverage.test.ts`, `coverage_test.dart`) include every role pair All can deal, with the
  Serial Killer and Cupid together.
- AC3: every old record still replays unchanged in both engines.

**S23-3 · The screens (if accepted)**
- AC1: E-B14 fixed on both screens, with a widget test for a lone Serial Killer kill and a lone Sniper kill (Q6).
- AC2: P1 and P2 in English and Arabic.

**S23-4 · Games that can't stall (C)**
- AC1: the Vote timer in both engines: a test where it runs out with votes missing (they abstain), with nobody voting
  (E-V3), and with a tie; replayed byte-identical (E-V6).
- AC2: on the server, in the test runtime, the room wakes for the vote timer and closes the vote; a vote racing the end
  (E-V1); a 1.5.0 client in the room keeps working (E-V5).
- AC3: over Wi-Fi, the host's phone closes the vote when it runs out (a test against the local room).
- AC4: the setting in English and Arabic, with the countdown on the vote screen; screenshots on a small phone at large text.
- AC5: the last-three line: an engine test for when it shows and E-L1–L5 for when it doesn't, and a widget test on each screen.

**S23-5 · Release:** version 1.6.0, `ROLES16_BUILD` = the release run's build number.

## [David · Dev] What this changes
- **D1.** `mafiaRange('all')` gets the Lovers bands; `modeCounts('all')` gets B1's roles; `hasFramer` / `hasSilencer`
  include All (9+ / 11+). In both engines.
- **D2.** The `legacy` flag today means "before 1.4.0". All needs "before 1.6.0", so the setup carries the sender's
  build, and the record gets a new `rv` (4) so a replay knows which All deck it was. `replay()` accepts rv 4.
- **D3.** `winnerOf`: the mixed-couple check by side (Serial Killer his own side). One line in each engine.
- **D4.** The view's `lover.side` gets `'killer'` (and `'jester'` if Q7). Old phones never see it (the gate).
- **D5.** The gate: `ROLES16_BUILD` in `packages/protocol`, `roles16Build` in the app, the same checks as Lovers.

## Your questions
| # | Question | Ben's suggestion |
|---|---|---|
| **Q1** | Sprint 23 is All (Part B) and the fixes it found, nothing else? | Yes |
| **Q2** | (was R2) All's table as in B1? | Yes |
| **Q3** | (was R3) 13 players with 4 Mafia leaves no plain Citizen: keep it, or move the Watcher to 15? | Keep it; it's All. We look again after real games |
| **Q4** | (was R4) E-B1–B8 as suggested (new: B1 the "Serial Killer" side, B2 the Lovers win)? | Yes |
| **Q5** | (was R5) The Hunter until 16 and the Sniper from 17 (as Lovers), or the host chooses? | As Lovers |
| **Q6** | E-B14: fix "the Mafia killed" in this sprint, in every mode it happens? | Yes; it is a live bug |
| **Q7** | E-B15: a Jester lover shows his partner "Jester", or stays "town"? | Stays "town": the Jester wins by being voted out, and a partner who knows can play into it |
| **Q8** | P1 and P2? P3 later? | P1 and P2 now, P3 later |
| **Q9** | Version 1.6.0 with a new gate? | Yes |
| **Q10** | The Vote timer's default: off, or 60 s? | **60 s**: off by default would leave the stall in every game whose host never opens Settings |
| **Q11** | Hide the Vote timer in pass-and-play? | Yes: one phone can't stall, and the group votes aloud |
| **Q12** | The Vote timer with no gate (old phones in the room just see the result)? | Yes |
| **Q13** | The last-three line only when "Reveal roles" is on? | Yes: otherwise it tells the table how many Mafia are left |
| **Q14** | The line for everyone, or only on the Jester's screen? | Everyone: it's true for the whole table, and showing it only to the Jester would mark him |
| **Q15** | Can the host pause or extend the vote timer? | No (E-V7) |
