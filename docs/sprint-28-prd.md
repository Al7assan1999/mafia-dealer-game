# Sprint 28 PRD: voice messages you can pause, speed up and drag; toasts on top; one room for many invites; the Home Continue card

**[Ben · BA]** Input: his list of 2026-12-13 and his choice the same day (Home: option A, the Continue card).
App only (1.7.5): no server change, no D1 migration. Routine sprint: **David builds** from this PRD and the main
session's plan. Player Stats, the rank ladder and the rank icon wait for his answers and become Sprint 29.

## 1. Audit (code, measured, the old app)
- **Voice** (`chat_screen.dart` `_play` / `_voice`): a second tap *stops* and the next tap starts again from 0:00; the
  progress line is a `LinearProgressIndicator`, so it can't be dragged; there is no speed. The clip is fetched from the
  room on the first tap (`voiceOf`). The audio library we already have (`audioplayers` 6) can pause, resume, seek and
  change the speed: nothing to add.
- **Toasts** (`core/feedback.dart` `toast()`): a bottom `SnackBar`, used in 57 places through `toast()` / `toastErr()`
  plus 3 straight `SnackBar`s in `state/active_room.dart`. The keyboard and the gesture bar sit on top of it. **The old
  app's toast was at the top** (`#toast { top: 18px }`, it slid down), so this also brings back the old app's place.
  The invite banner (`note_banner.dart`) already sits on top, below the top bar, and swipes away up or sideways.
- **Invite from Home** (`friends_drawer.dart` `_inviteNew`): no guard. Each tap on "Invite" while I'm in no room calls
  `createRoom()`; three quick taps make three rooms, the drawer closes on the first one back, one room opens with one
  friend invited, and the other rooms sit empty.
- **Home** (`home_screen.dart`): resume, Back to room, Resume hosting, Back to Wi-Fi, the update card and the guide
  offer are all added between the title and New game. Measured with a widget test (scroll overflow, text 1×):

| Home shows | 360×640 | 393×851 |
|---|---|---|
| nothing extra | **49 px** | 0 |
| the guide offer | 155 px | 0 |
| Resume game | 156 px | 0 |
| Resume + Back to Wi-Fi | 219 px | 8 px |
| everything (guide, resume, Wi-Fi) | 325 px | 114 px |

**Ben's own find (nobody raised it):** on a small phone (360×640) **Home scrolls even with nothing extra on it** (49
px). Collapsing the logo only when an extra shows would leave that; AC6 covers it.

## 2. Acceptance criteria

### Voice messages
**AC1: pause and resume.** A tap plays; a tap while playing **pauses** (the icon turns to play); the next tap carries on
from there. Starting another voice message pauses the first, which keeps its place while the chat is open. At the end
it goes back to the start. A message that is playing shows the time played (`0:12`), otherwise its length.
- *Test:* play, pause at a known place, play: it resumes there (a fake player seam, since tests run silent).

**AC2: speed.** While a message plays or is paused, a small chip beside it shows `1×`; a tap cycles 1× → 1.5× → 2× → 1×
and takes effect at once. The speed holds for the next voice messages (see Q1).
- *Test:* cycle the chip; the player gets 1.5, 2, 1.

**AC3: drag to a place.** The progress line becomes a slider: drag it (or tap a point) to jump forward or back, while
playing or paused. Dragging a message that hasn't played yet fetches it and starts from there. Not while recording
(as the play button today). Direction in Arabic: see Q2.
- *Test:* drag to the middle: the player seeks to half the length; a drag on an unplayed message fetches it once.

### Toasts
**AC4: on top, swiped away.** Every toast (the 57 `toast()` / `toastErr()` calls and the 3 in `active_room.dart`)
shows at the top, under the status bar; on a screen with an app bar, just below it; on Home, below the account bar. It
never covers a top bar. It slides in, stays 2.5 s as today, and goes with a swipe up or sideways or a tap; a new one
replaces the old. If the invite banner is up, the toast goes below it (Q3).
- *Test:* a toast on Home, on a screen with an app bar, and in a room: its top is below the bar; a swipe up removes it.
  Screenshots in English and Arabic, with the keyboard open (it's no longer hidden under it).

### Invites
**AC5: one room for many invites.** From Home (no room), the first "Invite" tap creates the room; taps on other friends
while it's being made join the same invite list and their buttons say "Invited" at once. The one room opens and every
friend on the list is invited. A second tap on the same friend sends one invite. If the room can't be made, one error
and the list is cleared.
- *Test:* three taps on three friends before the fake server answers: `createRoom` called once, three invites to the
  one code. A failing create: one error toast, no room.

### Home
**AC6: the Continue card (his option A).** Resume game · Round N (with Discard, asked first as today), Back to room,
Resume hosting and Back to Wi-Fi become lines of **one Continue card**, each with its action, in that order. Whenever
the card, the update card or the guide offer shows, the big logo and title collapse into a small header (the mark and
the name in one row); the card takes their place, above New game. New game, Wi-Fi, Online and the tiles never change
order. The hero also scales with the screen height, so a small phone with nothing extra doesn't scroll.
- *Measured targets (the same test as §1):* no scroll at 360×640 with nothing extra or with any **one** extra; no
  scroll at 393×851 with **everything** on. Beyond that (a small phone with several extras, or large text) it may
  scroll, and the report states by how much.
- Back to room still shows only when the room isn't minimized (the room bar covers that case), as today.

## 3. [BA] proposals (for him to accept or drop)
- **P1 (voice, as WhatsApp):** when a voice message ends, the next unplayed one right after it plays by itself.
- **P2 (toasts):** errors stay 4 s, other toasts 2.5 s (an error is the one people need to read).
- **P3 (Home):** the Continue card's online line says how many are in the room ("Room ABCD · 5 players"), when the app
  already knows.

## 4. Questions (Ben's recommendation first)
- **Q1:** the voice speed: **remembered on the phone** (next time it's still 1.5×), or back to 1× each time the chat
  opens?
- **Q2:** in Arabic, the voice slider **follows the reading direction** (fills right to left, as the chat), or always left
  to right like the time under it?
- **Q3:** a toast while the invite banner is up: **below the banner**, or it waits until the banner goes?

## 5. Not in this sprint
Player Stats revamp, the rank ladder carousel and the rank icon (Sprint 29, after his answers); the Play production
questionnaire (not code; drafted separately once he pastes it).
