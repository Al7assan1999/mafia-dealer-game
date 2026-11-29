# Sprint 22 PRD: fair stats, ready for the public, testing by roles, the All mode with every role (1.5.0)

**[Ben · BA]** Inputs:
- His stats rulings T1–T10: `docs/sprint-22-stats-research.md` and `docs/decisions.md`.
- The testing ruling of 2026-11-27.
- "All gets every role", moved here from Sprint 21 (R1).
- Danial's side review of the Cloudflare usage report, 2026-11-29 (Part D).

Your questions are at the end (R1–R16).

## Scope
| Part | What | Why now |
|---|---|---|
| **A** | Fair ranking, fair "Best X", the MVP by points | Your friends' complaint; T1–T10 are ruled |
| **B** | All gets every role (the Serial Killer, Cupid, the Silencer, the Framer, the Hunter or the Sniper, the Mayor, the Watcher) | Deferred from Sprint 21. It's the first mode where the Serial Killer meets Cupid |
| **C** | Testing by roles and small tables, not by every setup | Your ruling. The 50-games run took 134 minutes, and it would grow with every role |
| **D** | Ready for the public on Cloudflare: rooms that sleep, running totals for the board | Danial: as it stands, Free runs out at about 200 players a day, and the board gets slower with every game |

**Part C comes first.** **Parts A and D are built together:** the running totals (D2) hold Part A's numbers. Part B adds the first role pairs no mode has had (the Serial Killer with Cupid), and Part C's tests are what finds their bugs.

---

## Part A: fair stats (ruled; how it will work)

### A1. The overall ranking
- **Score:** an adjusted win rate = (wins + 20 × average) ÷ (games + 20).
  - "Average" is the win rate of every seat in every valid game, worked out by the server each time.
  - Today it's about 60%.
- **Who is ranked:** 5 games and up. Under 10 games you're **"Provisional"**, listed below the ranked players.
- **On screen:** "64% · 4 of 5". Every rate has its games count next to it.
- **A line on the stats screen:** "Everyone starts with 20 average games, so a short streak doesn't beat a long record."

### A2. "Best X" and the best role on a profile
- **Score:** the same formula per role, with 10 average games at that role's own average (the Mafia's is about 35% today).
- **Eligible:** 5 games in the role.
- **Example:** Mafia 3 of 3 is not eligible; Mafia 15 of 25 scores 53% and holds "Best Mafia: B, 15 of 25".
- **The count titles stay as they are:** most Mafia caught, most saves, most often killed first.

### A3. The MVP by points (winning side only)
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

- **Ties:** the most points, then the fewest wrong votes, then the longest survivor, then seat order.
- **The Jester and the Serial Killer** keep their own win's MVP. **The Lovers:** the one of the two with more points. **A draw:** none.
- **The end screen** gives only the MVP's reason: "MVP: Sara · Detective · caught 2 Mafia (+6), voted out 1 Mafia (+2)".
- **Old games' MVPs are recomputed** with the new rule (one rule everywhere).

### A4. The switch
Titles move to whoever now holds them, **quietly, once**, with no "you lost a title" notes. After that, notes work as today.

### Ben's edge cases for Part A
| # | Case | Ruling |
|---|---|---|
| E-A1 | Who voted for whom isn't in the game's log, only in the saved game's list of actions | Points come from that list. A game without it (pass-and-play "decide together", games before records were kept) gets no vote points |
| E-A2 | A framed Citizen read "Mafia" | No points; it's a wrong read |
| E-A3 | The Doctor saves himself | +3, he saved the night's target |
| E-A4 | A Bodyguard who dies covering someone | +3 |
| E-A5 | A player removed by the host | Their points stand; they can't be MVP |
| E-A6 | A town win where nobody scored | The longest survivor, then seat order |
| E-A7 | A player on the board who hides themselves or is banned | Stays off the board, as today. Their games still count toward the average |
| E-A8 | The average itself with very few games (a new server, a new season) | With fewer than 30 games in a role, that role uses the overall side's average (town, Mafia, neutral) |
| E-A9 | **Old phones (1.4.x)** read the board and show its number as a "win rate" | They'd show the adjusted 64% as a win rate (R10) |
| E-A10 | Old phones compute the MVP themselves with the old rule | A 1.4.x phone and a 1.5.0 phone can name different MVPs for the same game. No crash. It goes away when they update |

### [BA] proposals for Part A (yours to accept or drop)
- **P1. "2 more games to be ranked"** on your own profile while you're under 5. Why: players see the minimum instead of wondering why they're missing.
- **P2. "Your rank: 4th (up 2)"** on the end screen of a game that counts. Why: the genre's habit (every ranked game shows the change), and it shows the new ranking working.
- **P3. The MVP's reason in History,** under each game. Why: the reason is already worked out, and today History shows only the name.

---

## Part B: All gets every role

Today All is the Sniper, the Jester and the Bodyguard from 9 players, with the Classic stepper's Mafia count.

### B1. The new All table
Never the Sniper with the Hunter. **Bold** = the default count. The lean applies as in §8.

| Players | Mafia | Their powers | Town | Neutral |
|---|---|---|---|---|
| 9–10 | 2 or **3** | the Godfather and the Framer (+ a plain Mafia at 3) | Doctor, Detective, Bodyguard, **Hunter**, Citizens | Jester |
| 11–12 | **3** | + the **Silencer** | + Mayor, **Cupid** | Jester |
| 13–16 | 3 or **4** | the three | + Watcher | Jester, **Serial Killer** |
| 17–20 | 4 or **5** | the three | the **Sniper** instead of the Hunter | Jester, Serial Killer |

- These are the Lovers mode's Mafia bands, already in the app.
- **A full table:** at 13 players with 4 Mafia there's no plain Citizen left (4 Mafia, 7 town powers, 2 neutrals). Every seat has a power. That fits a mode called All, but it is the most crowded table we deal (R3).

### B2. Where the Serial Killer meets Cupid (13+): the first time in any mode
Quin flagged these as latent in Sprint 21 (Q12). They must be ruled before All deals both.

| # | Case | Ben's suggestion |
|---|---|---|
| E-B1 | A lover's partner is the Serial Killer: what "side" does the lover see? | "Serial Killer" (R4 shows the side, and a Mafia partner shows "Mafia") |
| E-B2 | The Serial Killer and a town lover are the last two | **The Lovers win** (a mixed couple = two different sides). Today's engine would give it to the Serial Killer |
| E-B3 | The Serial Killer and a Mafia lover are the last two | The Lovers win (the couple check comes before the draw, as today) |
| E-B4 | The Serial Killer picks his own lover at night | Allowed (his choice); the pick shows "Your lover". He then dies of a broken heart |
| E-B5 | A Jester lover and a town lover are the last two, no Mafia left | **As today: the town wins.** The Jester's only win is being voted out (E-C1). This case already exists in the Lovers mode, so changing it would change 1.4.0 games |
| E-B6 | Cupid links a player the host removes before the night ends | **As today:** the partner is told about a lover who is gone. No broken heart, and no couple win (it needs both alive). It already exists in the Lovers mode, and changing it would change saved 1.4.0 games |
| E-B7 | A dead Hunter with nobody left to shoot (the Serial Killer's last kill) | **As today:** his only choice is "Hold fire" (or the timer), then the draw. It can already happen in Lone Wolves at 17+ |
| E-B8 | The Serial Killer is a lover and his partner is voted out | He dies of a broken heart; the win check runs (he can't win from the grave) |

### B3. Other All cases
| # | Case | Ruling |
|---|---|---|
| E-B9 | The Framer frames the Serial Killer | The Detective reads him "Mafia" that night (a frame works on anyone not Mafia) |
| E-B10 | The Silencer silences the Serial Killer | He can't vote that day (as anyone) |
| E-B11 | The Watcher watches the Serial Killer's victim | He sees the Serial Killer as a visitor (as in Lone Wolves) |
| E-B12 | A 1.4.x phone in an All lobby | All deals only when every phone is on 1.5.0 (as Lovers and Lone Wolves did) |
| E-B13 | A 1.4.x host's All game | The old deck, as today (the build that sent the setup decides, Sprint 21 Q6) |

---

## Part C: testing by roles and small tables (ruled 2026-11-27)
- **C1. Every deal, every setup.** Checking that each setup deals a valid deck is cheap, so it stays exhaustive (all modes, sizes, counts and rule mixes), with no games played.
- **C2. Play a 3-wise sample.** Pick setups so every triple (mode × size, role × rule, rule × rule) appears at least once, and play those.
- **C3. Any role mix, dealt directly.** Decks that no mode deals (for example the Serial Killer + Cupid + the Silencer at 7 players) are played too. This is what tests All's new pairs.
- **C4. Small tables, every possible game.** At 5–7 players over a few days, try every sequence of moves. That's a proof at that size, not a sample.
- **C5. Property-based tests with shrinking**, on a time budget: 5 minutes in CI, longer nightly. A failure is cut down to the smallest game that still fails.
- **C6.** The old 50-per-combination run is retired once C1–C5 have found everything it finds. **Proof:** re-introduce Sprint 20's Doctor hang and Sprint 21's empty Mafia pick, and C must catch both.

---

## Part D: ready for the public on Cloudflare (Danial's side review, 2026-11-29)
**[Danial · Release]**, from the Cloudflare usage report of 15–29 November (read-only) and the measured numbers:
> As the code is now, I wouldn't publish it publicly on the free plan. It's fine for a closed test with friends, but
> three things will break on Free well before we have real numbers of players. All three are fixable, and worth fixing
> even on Paid, because they would also be our biggest costs there.

| Free plan limit | What we measured | Runs out at |
|---|---|---|
| Durable Object time awake, 13,000 GB-s a day | A room stays awake for the whole game, about 160 GB-s per game | **~80 games a day, about 200 players. This breaks first** |
| D1 rows read, 5M a day | Every app start and every game end re-reads every game ever played | **At about 1,000 games in the database**, a few weeks after launch, whatever the player count |
| CPU per request, 10 ms | The slowest 1% already take 48 ms | **Already over.** Those requests can fail at random |
| Durable Object requests, 100K a day | ~205 per game | ~490 games a day |
| Worker requests, 100K a day | – | well beyond the others |

**[David · Dev] checked the code:**
- While any phone is connected, the room's wake-up is set for when the next connection could go stale (30 s, `STALE_MS` in `server/src/room.ts` `schedule()`). So it never sleeps during a game, as Danial said.
- The board and the titles read every valid game on each request (`onlineGames` and `refreshTitles` in `server/src/stats.ts`). The code's own note says to keep running totals "when games reach the thousands".

### D1. Let rooms sleep between actions
- Wake the room only for what needs a clock: the night timer, the Hunter's timer, and closing an empty room after 12 hours.
- A dead connection is found when it matters: when the next message arrives, when the host acts, or when the phone's own disconnect comes in.
- David confirms the 30 s wake-up is the cost before changing it, by measuring wake-ups per game in the test runtime.

### D2. Running totals for the board and the titles
- Keep per-player totals, updated once when a game ends (or when it starts or stops counting), instead of re-reading every game.
- **Built with Part A's numbers:** wins and games per player, per role and per source, plus the averages. The ranking, "Best X" and the titles all come from these totals.
- The "Last 30 days" filter needs totals per day (R15).
- A player's own profile still reads their own games (bounded by how much they play, not by everyone's history).

### D3. The 48 ms requests
Most likely the same board work (it decodes every game in the Worker), so D2 should fix it. Danial confirms with live logs (`wrangler tail`, read-only) before and after.

### D4. Later (not this sprint)
Online notices to friends on every join and leave: cheap at our size. Batch them if they show up in the numbers.

**Danial's estimate:** D1 and D2 lift Free from about 200 players a day to roughly 1,000, and keep the Paid bill near the $5 minimum.

**Danial's advice: switch to Paid ($5) on launch day anyway.** Even after the fixes, Free's daily cut-off takes the whole game down for everyone until midnight UTC. That's the wrong risk for a launch (R14).

### Ben's edge cases for Part D
| # | Case | Ruling |
|---|---|---|
| E-D1 | A phone loses its network silently (no disconnect arrives) | Today it's marked away within 30 s. After D1, it's marked away the moment it matters: the next message in the room, or the host's "Continue anyway" (which reads each phone's last ping then) |
| E-D2 | The host's phone drops silently | The controls pass at the next tap anyone makes (today: within 30 s). A table where nobody taps anything just waits, as it would anyway |
| E-D3 | The night timer or the Hunter's timer | They still wake the room (they need a clock) |
| E-D4 | Everyone leaves | One wake-up after 12 hours closes the room (as today) |
| E-D5 | A game starts or stops counting later: the admin marks it invalid, a Wi-Fi game is approved, an old player is linked to an account | The totals of every player in that game are updated at that moment |
| E-D6 | The switch to totals at release | Built once from every game, quietly (T9), and checked against today's way of counting the same games |
| E-D7 | Hidden or banned accounts | Filtered when the board is read, as today |
| E-D8 | Old phones (1.4.x) | They read the same board answer, so nothing changes for them beyond R10 |
| E-D9 | The migration | It only adds a table, with a rollback that drops it. It's safe before the new Worker is live (Danial's rule) |

---

## Acceptance criteria
**S22-1 · Testing (C)**
- AC1: C1–C5 run in CI in under 10 minutes, in both engines (the Dart engine gets C3 and C4 too).
- AC2: the two old bugs, put back on purpose, are caught by C, and the failure is shrunk to a small game.
- AC3: every old record still replays unchanged in both engines.

**S22-2 · Stats (A)**
- AC1: A's ranking, "Best X" and MVP rules as tests on the server and in both engines (the MVP is computed on the phone too).
- AC2: the friends' cases as named tests: Mafia 3/3 vs 15/25, 4/5 vs 40/70, a Citizen MVP by votes, a seat-order tie broken by points.
- AC3: the switch moves titles with no notes (a server test).
- AC4: old phones get a board they can read (R10) and don't crash.
- AC5: the screens in English and Arabic on a small phone at large text: the board with "Provisional", the profile, the MVP's reason.

**S22-3 · All (B)**
- AC1: the All table deals in the setup, the lobby and Wi-Fi; the gate (E-B12).
- AC2: E-B1–B13 as engine tests in both engines, replayed byte-identical.
- AC3: C3's role-mix tests include every pair of roles All can deal.

**S22-4 · Ready for the public (D)**
- AC1: in the test runtime, a whole game wakes the room only for the night timer, the Hunter's timer and the idle close. A silently dropped phone is still marked away when someone next acts (E-D1, E-D2).
- AC2: the board, the titles and an app start read the same number of rows with 1,000 games in the database as with 10 (a server test reading D1's rows-read count).
- AC3: the totals give the same board and titles as today's way of counting, on the same games (a test), and stay right when a game starts or stops counting (E-D5).
- AC4: after the release, Danial measures for real: the slowest requests under 10 ms of CPU (`wrangler tail`), the GB-s per game and the rows read per app start in Cloudflare's analytics. The numbers go in the report.
- AC5: a load test (scripted games against the test runtime, with Quin's additions) is re-run, and its numbers replace Danial's estimates.
- AC6: the migration only adds a table, with a rollback.

**S22-5 · Release:** version 1.5.0+10; a 1.5.0 gate, if B ships (R12).

---

## [David · Dev] What this breaks today
- **D1.** The MVP needs the votes, which are only in the saved game's list of actions. So `mvp()` takes the record, not only the stats, and History's detail page needs the record for online games (the server already keeps it).
- **D2.** The board's averages are read from every valid game on each request, as the board already is (a `ponytail:` note says to keep running totals once there are thousands of games). No new D1 writes.
- **D3.** All's deck changes, so 1.4.x phones must not deal it. That's a new gate: `ROLES15_BUILD` = the next release run.
- **D4.** The engine's couple check counts "two different sides" with the Serial Killer as his own side (E-B2). It's one line, and it changes no old game: no mode before All has both.

---

## Your questions
| # | Question | Ben's suggestion |
|---|---|---|
| **R1** | Scope: A, B, C and D in one sprint, or A, C and D now and B (All) in Sprint 23? | **A, C and D now, B in Sprint 23.** A is what your friends asked for, D must come before Play, and C should exist before All's new pairs |
| **R2** | All's table as in B1? | Yes |
| **R3** | 13 players with 4 Mafia leaves no plain Citizen: keep it (it's All), or move the Watcher to 15? | Keep it |
| **R4** | E-B1–B8 as suggested? Only E-B1, B2 and B4 are new behaviour (no mode has had the Serial Killer with Cupid); B5–B7 stay as 1.4.0 plays them | Yes |
| **R5** | The Hunter until 16, the Sniper from 17 (as Lovers), or the host chooses? | As Lovers |
| **R6** | E-A8: a role with fewer than 30 games uses its side's average? | Yes |
| **R7** | P1 "2 more games to be ranked"? | Yes |
| **R8** | P2 "Your rank: 4th (up 2)" on the end screen? | Yes |
| **R9** | P3 the MVP's reason in History? | Yes |
| **R10** | Old phones (1.4.x) show the board's number as a "win rate": send them the adjusted score (the order matches what they show), or the raw rate (the number is true, but the order looks wrong)? | **The adjusted score.** The order is what friends argue about, and it's gone once they update |
| **R11** | C6: retire the 50-games run once C is proven? | Yes, after AC2 |
| **R12** | Version: 1.5.0 (a new gate only if All ships in this sprint)? | 1.5.0 |
| **R13** | Part D in this sprint, before publishing to Play? | Yes |
| **R14** | Switch the Cloudflare account to Paid ($5 a month) on launch day? It's your account, so you'd make the switch | Yes (Danial) |
| **R15** | Keep the board's "Last 30 days" filter? With totals it needs a small per-day table | Keep it |
| **R16** | Online notices to friends: batch them later, only if the numbers show them? | Later |
