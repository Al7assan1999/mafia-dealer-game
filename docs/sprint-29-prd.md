# Sprint 29 PRD: Player Stats revamp, the rank ladder in the middle, new rank emblems

**[Ben · BA]** Input: his list of 2026-12-13 (UI items 1 and 2). App (1.7.6), plus one small additive server field if he
takes Q4. Routine sprint: **David builds** from this PRD and the main session's plan. Not to start before his answers
to Q1–Q5.

## 1. Audit (code, the old app, Brad)
- **Player Stats** (`stats_screen.dart`): three stacked rows of filter chips (This season / All time; Global / Friends;
  every mode in a sideways strip) take about a quarter of the screen before the first player. They work, but they read
  as three unrelated rows and the mode strip hides most modes off-screen.
- **No navigation:** the board (up to 100 rows) and "Best by role" are one long list; to reach the roles you scroll past
  the whole board. Nothing takes you to your own row.
- **The ladder** (`showTierLadder`, `stats_common.dart`) is a bottom sheet behind a small medal in the app bar (and a tap
  on the rank card of a profile): a vertical list, easy to miss.
- **Rank icons** (`tierIcon`): stock Material icons (shield outline, shield, ribbon, diamond, trophy), no family look;
  used on the board, the profile, the ladder and the end screen's rank change (`rank_change.dart`).
- **Old app:** its stats screen was a win-rate board (S8 parity, done); it had no tiers or ladder, so nothing to match.
- **[Brad · Market]** (sources in his note): Clash Royale's Trophy Road is a sideways path with your friends on it;
  Valorant and Brawl Stars split tiers into I/II/III steps; mafia games name five ranks Associate, Soldier, Capo,
  Underboss, Godfather (the same count as ours); filters work best as one segmented control plus the rest behind one
  "Filters" control, with 48 dp targets. No Arabic Mafia app he found has ranks at all.

**Ben's own find (nobody raised it):** the board returns at most 100 players and **your position isn't sent** (only
your rating). Below 100th, a "jump to me" has nowhere to go and the app can't say "#143". See Q4.

## 2. Acceptance criteria
**AC1: one tidy filter bar.** Under the app bar: a full-width segmented control **This season | All time**; below it, a
segmented **Global | Friends** and a **Mode** dropdown (all modes, each with its name) on one row. Every control is at
least 48 dp tall; nothing scrolls sideways. A change reloads as today and keeps the other two choices.
- *Test:* each control changes the request (`mode`, `scope`, `season`) and leaves the others; 360×640 at text 1.3 in
  Arabic: no overflow.

**AC2: navigation.** Two tabs under the filters: **Leaderboard | Best by role** (tap or swipe). On Leaderboard, a "You"
row is pinned at the bottom: your position, rating and tier (or "N more games to appear"); a tap scrolls to your row
and highlights it. Pull to refresh stays.
- *Test:* the tabs switch; with me 60th, a tap on the pinned row brings my row on screen; with fewer than 10 games the
  pinned row says how many to go.

**AC3: the ladder in the middle, sideways and smooth.** The tiers as a horizontal carousel on the Stats screen, between
the app bar and the filters, centred on **your** tier when it opens: each tier a card (its emblem, name, points range),
the centred one full size, its neighbours smaller and dimmed; it snaps tier by tier, with momentum. Under it: your
rating and a progress bar "N points to Gold" (Master: "Top tier"). The same carousel replaces the ladder sheet from a
profile's rank card (Q5).
- *Smoothness:* it scrolls with the platform's page physics, the cards are painted once (no network, no rebuilds
  while scrolling); Quin checks it on a compiled build (profile mode) with the frame chart: no frame over 16 ms while
  flinging.
- *Test:* opens centred on my tier (bronze, gold, master); a fling moves one tier and snaps; Arabic runs right to left.

**AC4: new rank emblems** (his pick in Q1). Drawn in code (no image files, sharp at any size), one per tier, in the tier
colours we have; they replace `tierIcon` everywhere: board rows, the pinned row, the ladder, the profile, the end
screen's rank change. Noir and neon both.
- *Test:* each tier paints at 16, 32 and 96 dp without overflow; a golden-file screenshot of the five, noir and neon,
  for Ben's review.

## 3. [BA] proposals (for him to accept or drop)
- **P1 (Brad):** friends on the ladder: small avatars of your friends under the tier they're in.
- **P2 (Brad):** a top-3 podium above the board.
- **P3 (Brad):** a season countdown ("Season ends in 6 days") beside This season.
- **P4 (Brad):** I / II / III steps inside each tier (smaller wins between 200-point gaps). Changes the rank rules, so
  only with his word; Ben leans no.

## 4. Questions (Ben's recommendation first)
- **Q1: the emblems:** **A, one emblem family** (the same hexagon, gaining wings, laurels, a gem and a crown), or B,
  mafia objects (fedora, ace, revolver cylinder, ring, crown)? Both are in the chat mockup; or describe another.
- **Q2: tier names:** **keep Bronze … Master** (they go with A), or rename to Associate, Soldier, Capo, Underboss,
  Godfather (they go with B; every screen and the bell's text change)?
- **Q3: "the middle of the screen":** **the carousel on the Stats screen itself, above the filters**, or a separate
  full-screen ladder that opens in the middle (as the sheet does today)?
- **Q4: your position past 100th:** **the server sends it** (one extra count, an added field old phones ignore), or the
  app shows "100+"?
- **Q5: a profile's rank card** opens **the same carousel** (centred on that player's tier), or stays as the list?

## 5. Not in this sprint
The questionnaire for Google Play production (not code).
