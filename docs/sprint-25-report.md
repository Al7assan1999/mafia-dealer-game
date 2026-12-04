# Sprint 25 report: 1.7.1, the Play build (small release)

Not a full sprint: a small release after the Play launch, 2026-12-03. No PRD. Built and checked by [David · Dev] and
[Quin · QA] in one session, released by [Danial · Release]. Everyone on Sonnet 5.5.

## What changed
- **[David · Dev] No "Check for updates" in the Play build.** Home's footer takes `canCheck` (default `selfUpdate`);
  the Play build runs with `SELF_UPDATE=false`, so the link is gone and "What's new" stays.
- **[David · Dev] The Play build leaves the update push topics.** A phone that moved from the GitHub APK to Play may
  still follow `updates_en` / `updates_ar` and hear "new version" before Play has it. On start, the Play build now
  unsubscribes from both (`Updater._topic`). The GitHub build is unchanged.
- **[David · Dev] Wi-Fi hosting shows the Wi-Fi / hotspot address.** `Players join at 10.2.0.2` was a VPN's address.
  `rankAddresses` (`lan.dart`) puts Wi-Fi (`wlan`, `swlan`, `ap`) first, then other private networks, and drops VPN
  interfaces (`tun`, `tap`, `ppp`, `wg`, `utun`, `ipsec`, `vpn`). The room scan no longer sweeps a VPN's subnet.
- **[Danial · Release] Docs:** `docs/play-setup.md` has the Play status (closed test running, Alpha 1.7.0 published,
  14-day clock, foreground-service declaration done); the old "Still open" line in the Sprint 24 report is closed.

## Evidence
- New tests in `app/test/s25_play_test.dart`: footer with and without the check; Play build leaves both topics;
  GitHub build keeps its language topic; address ranking (Wi-Fi first, hotspot, VPN never, public never).
- Full suite: 289 passed. CI green on `main` (#67) and on the branch (#66).
- Release run #30 (from `main`, commit 49cd769) green on every step: GitHub release 100030, server record, push, and
  **the automatic upload to the Play closed track** (first time it ran by itself; version code 105030).

## Challenge log
- **[Quin · QA] → [David · Dev]:** does the topic fix reach phones that already have 1.7.0? **No.** It runs only once
  a phone has this build. Result: the release push of run #30 reached the testers' 1.7.0 phones, and Alhassan got an
  update notice with nothing to install (Play had not approved 100030). Reported by him, not caught by us first. Open
  item below.
- **[Quin · QA] → [Danial · Release]:** was the VPN fix tried on a real phone? **No**, only with sample interface names.
  Needs a check on his phone with a VPN on.
- **[Danial · Release] → himself:** asked "stop the GitHub updates?" and did not wait for the cpr; he answered with
  the meaning of `cpr`. Rule kept: `cpr` means commit, push to `main`, run the release.

## Still open
- **The push goes out when we release, before Play approves.** Play testers on the old build keep getting early
  "new version" pushes until they install this one. Fix when the GitHub APK is retired (hold the push until Play
  approves), or skip the push for a Play-only release.
- **GitHub APK players** still self-update from GitHub (his call: both channels stay until production is approved).
- **VPN check on a real phone**, and Play review of 100030.
- Not done: `graphify update .` (the tool is not installed in the cloud session; run it on his machine).
