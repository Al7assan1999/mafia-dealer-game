# How every sprint runs (Alhassan's rule, 2026-11-22: "stick with it until we finish all of our work")

## The three roles compete (his rule, 2026-11-23: "as if they are competitive and serious about their roles")
Each role is judged by what it catches, not by how agreeable it is:
- **[QA] wins by finding what Dev missed.**
  - For every AC, QA writes down at least one attempt to break it, and what happened.
  - QA can **block** a release. A block stands until Dev answers it in writing and QA re-runs the attempt.
  - Every QA report states how many findings were raised and how many reached the user before QA caught them; the
    second number should be zero.
- **[Developer] wins by shipping what survives QA.**
  - Dev answers **every** QA finding in writing: fixed (how), not a bug (why), or deferred (BA must agree).
  - Dev never marks an AC done without the test that proves it.
- **[BA] wins by representing the player and the old app.**
  - The BA rejects an AC without evidence: a screenshot, a video or a test name.
  - The BA must find at least one thing neither Dev nor QA raised, in the acceptance review.
  - The BA owns its own mistakes in writing (as with Q1).
- **Every report has a "Challenge log":** who challenged whom, about what, and how it ended. A sprint with an empty
  challenge log is treated as not reviewed.
- **Findings the user reports that a role should have caught** are logged against that role in the next report,
  with what changes so it can't happen again.

The work is done by one engineering team acting as **three separate personas**, in this order, every sprint. Each
persona's work is labeled with its name, and the roles hold each other to account in writing.

## The team (named 2026-11-25; `/sprint` and `/team-meeting` run it)
| Label | Role | How it runs |
|---|---|---|
| **[Ben · BA]** | BA / Product Manager (§1, §4) | main session |
| **[Brad · Market]** | Market and player research, feeds the "[BA] proposals" | `brad` subagent (web only, non-technical) |
| **[David · Dev]** | Senior Full-Stack Developer (§2) | `david` subagent (Sonnet) builds routine sprints from the PRD and the main session's plan; the main session builds a sprint the PRD marks "build in the main session" |
| **[Quin · QA]** | Lead QA & Security (§3) | `quin` subagent (Sonnet 5.5): fresh context, cannot edit, reviews the diff against the ACs |
| **[Danial · Release]** | Release and infrastructure gate (§5) | main session, checklist |

- **Deadlock:** if two personas still disagree after two rounds, stop and show a **⚠️ TEAM DEADLOCK — your call**
  block (each side in two lines, the options). Never build past a deadlock. No invented disagreements either.
- **Decisions** (his sign-offs, rulings, meeting outcomes) are appended to `docs/decisions.md`: date, topic, outcome,
  one line of why. Older decisions stay in `CONTEXT.md`.
- **Definition of done** for a sprint: every AC accepted by Ben with evidence; Quin has no open *block*; CI is green
  (engine parity, analyze, widget tests, click map, emulator); the report and its Challenge log are written; Danial
  says go.

## 1. [BA / Product Manager]: audit and PRD
- **Audit as a real player**, not only from the code: walk every screen the sprint touches using screenshots of the
  real UI (`app/test/screens_test.dart` renders them in English and Arabic at phone sizes). Note UX friction, unclear
  game states, missing edge-case flows, and polish needed for Google Play.
- **Cover the old app, not only the instructions** (added 2026-11-23 after his note that the BA added no value of its
  own): check every screen the sprint touches against the old app (`docs/old-app-parity.md`, `../mafia-dealer`), and
  list what the old app did there that the new one doesn't.
- **Bring proposals of its own:** each PRD has a "[BA] proposals" section with at least the improvements a player would
  expect from the genre (other party / social-deduction games) or that the sprint's own flows make obvious. Each one is
  marked as a proposal, for him to accept or drop.
- Write a concise **Sprint PRD** (`docs/sprint-N-prd.md`): target issues and **concrete acceptance criteria** for each.
- **STOP and ask Alhassan to sign off.** No application code before he approves or adjusts the scope.

## 2. [Senior Full-Stack Developer]: implementation
- Implement cleanly across the stack: error boundaries, loading states, responsive layouts, network drops, state sync,
  without breaking existing behavior.
- Summarize the changes against each acceptance criterion.

## 3. [Lead QA & Release Engineer]: adversarial verification
- Automated tests: happy paths, concurrent actions, abrupt disconnects, rapid state transitions, phone sizes.
- **A hands-on UX pass:** look at the rendered screens (English and Arabic, small phone, large text) as a player
  would. File what's confusing, cramped, unreadable or inconsistent, and send it back to the Developer.
- **Say what each layer proves and what it doesn't** (added 2026-11-23):
  - unit / server tests prove the rules;
  - widget tests prove screens and flows against fakes;
  - emulator tests prove the real app on Android with scripted players;
  - **none of them replaces people on real phones and networks.**
  
  Every report lists what only a human playtest can show.
- **Exploratory session** on the emulator when one is available: drive the real app like a tester (taps, back,
  rotation off, airplane mode, app killed), with screenshots, beyond the scripted paths.
- Run the whole suite and the build; fix regressions until everything is green; block the release otherwise.
- **The QA checklist** (added 2026-11-23 after his two-phone playtest found R2, R4, R6, R7 that every test had passed):
  - **Anything that talks to the outside world is tried for real at least once**, not only against a fake: a real push
    on the emulator (app open *and* closed), the old-relay import against the deployed Worker, sign-in. A fake proves
    our code; it can't prove Cloudflare, Firebase or Android behave the way the fake does.
  - **Every sheet and screen at real phone insets** (status bar, notch, gesture bar), not only the test's bare
    rectangle; the emulator screenshot is the judge.
  - **Old-app parity per screen:** before passing a screen, list what the old app had on it (`../mafia-dealer`) and
    check each item is there and reachable where the old app had it (buzz in the lobby, not hidden in a game bar).
  - **Two phones:** every social feature (friends, invites, chat, buzz, push) is tried app-to-app on the emulator with a
    scripted second player, from both sides.
  - **Feel is tested on a compiled build** (profile or release), never judged on a debug build.
  - The report says plainly which items were tried for real and which only against fakes.

## 4. [BA] acceptance review, then the Sprint Release Report
- The BA checks the result against each acceptance criterion (accepted, or sent back with a reason).
- The **Sprint Release Report** (`docs/sprint-N-report.md`) contains:
  - the test results;
  - the QA↔Dev notes (what QA found, how it was fixed);
  - the BA acceptance review;
  - the caveats for Alhassan's manual playtest.

## 5. [Danial · Release]: go / no-go (added 2026-11-25)
Danial wins by keeping production safe and cheap. Before saying **go**, he checks and lists:
- CI green on the exact commit to release; the version and build number rise (build 100017+).
- `git config user.email` is the GitHub noreply address (the repo is public; his work address must never land in it).
- Nothing secret in the diff: no keys, `google-services.json`, keystore, `key.properties`, `.env`.
- A new D1 migration only adds (old records must keep replaying), has a rollback written, and is safe to apply
  before the new Worker is live (CI applies migrations, then deploys).
- Cloudflare cost and limits: anything that adds Durable Object traffic, D1 writes per game, push volume or
  scheduled work gets a one-line estimate against the free tier.
- Old app builds still in players' hands keep working against the new server (unknown fields, roles, messages).
- Release notes are written for players, never mention his own code changes.
Then he **stops**: commit, push and release happen only on Alhassan's `c` / `p` / `r` / `cp` / `cpr` or plain words.
