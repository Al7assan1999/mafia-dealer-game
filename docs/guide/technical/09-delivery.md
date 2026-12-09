# 9. Building, deploying and releasing

Everything is built by GitHub Actions; nothing is deployed from a laptop. Four workflows live in `.github/workflows/`.

| Workflow | Runs | Does |
| --- | --- | --- |
| `ci.yml` | every push and pull request | Tests, app builds, emulator tests; on `main`, deploys the Worker |
| `release.yml` | by hand only (Alhassan asks) | Builds and publishes a release: GitHub APKs and the Play bundle |
| `backup.yml` | Mondays 02:17 UTC, or by hand | Encrypted export of the live D1, kept 30 days |
| `nightly.yml` | every day 01:30 UTC, or by hand | The engine's random games for 25 minutes |

## 9.1 CI and deploy

<!-- fig: flows/ci | CI on every push -->
```mermaid
flowchart LR
  PUSH[push / pull request] --> T & A & E
  T["test<br/>npm run check (tsc)<br/>npm test: engine + server<br/>(random games 90 s)"]
  A["app<br/>Dart engine parity tests<br/>flutter analyze + test<br/>click map (every control)<br/>debug APK + release arm64 APK<br/>(artifacts, 14 days)"]
  E["emulator<br/>local Worker (wrangler dev, local D1)<br/>Pixel 6, API 34<br/>flutter integration tests"]
  T --> M{push to main?}
  M -->|yes| DEP["deploy<br/>1. wrangler d1 migrations apply --remote<br/>2. wrangler deploy<br/>3. secrets (Resend, admin, FCM)<br/>4. GET /v1/health"]
  M -->|no| END[done]
```
*Drawn from: `.github/workflows/ci.yml` (jobs `test`, `app`, `emulator`, `deploy`; `deploy` has `needs: test` and runs
only on a push to `main`). Database changes therefore reach production in the deploy, before the new Worker.*

## 9.2 A release

<!-- fig: flows/release | The Release workflow -->
```mermaid
flowchart TD
  A["Actions → Release → Run<br/>inputs: What's new notes; play_only"] --> T["Upload key required<br/>(a release must be signed)"]
  T --> V["Version from app/pubspec.yaml<br/>build = 100000 + run number"]
  V --> APK["Release APKs, one per processor<br/>(SELF_UPDATE on)"]
  V --> AAB["Play bundle (AAB)<br/>SELF_UPDATE=false, install permission removed,<br/>version code = build + 5000"]
  APK --> PO{play_only?}
  PO -->|no| GR[GitHub Release v&lt;version&gt;-b&lt;build&gt;<br/>with the three APKs]
  GR --> LR[settings.latest_release in D1<br/>the app's update check reads it]
  LR --> PU["Push 'new version' on topics<br/>updates_en / updates_ar"]
  PO -->|yes| AAB2
  AAB --> AAB2[AAB kept as an artifact]
  AAB2 --> PL["Google Play, closed testing (alpha)<br/>when the Play service account is set"]
```
*Drawn from: `.github/workflows/release.yml` (inputs `notes`, `play_only`; steps "Release APK", "Play bundle (AAB)",
"GitHub Release", "Tell the server", "Push 'new version' to every phone", "Google Play, closed testing").*

## 9.3 Two release channels, two ways to update

<!-- fig: diagrams/release-channels | GitHub build vs Play build -->
```mermaid
flowchart LR
  subgraph GH["GitHub build (testers, sideloaded APK)"]
    G1["App start / return to the app<br/>(at most every 10 min)"] --> G2["GET /v1/app/latest<br/>(the server's copy of the newest release;<br/>GitHub's API if that fails)"]
    G2 --> G3{Newer build?}
    G3 -->|yes| G4["Home: 'Update available · What's new'"]
    G4 --> G5["APK for this phone's processor downloaded in the app,<br/>installed with Android's PackageInstaller<br/>(no tap on Android 12+ after the first)"]
    GP["Push topic updates_en / updates_ar"] -.-> G1
  end
  subgraph PL["Play build (com.mafiadealer.game from Google Play)"]
    P1[Cold start] --> P2[Wait for Home, never over a room]
    P2 --> P3{"Play has an update<br/>(Play Core in-app updates)"}
    P3 -->|yes| P4[Google's full-screen update]
    P4 -->|"Not now"| P5[Asked again a day later]
    P4 -->|update| P6[App restarts on the new version]
  end
```
*Drawn from: `app/lib/features/update/updater.dart` (header comment, `PlayUpdates`, `GooglePlayUpdates`, `playWait`,
the topic switch at line 160), `app/lib/core/version.dart` (`selfUpdate`), `server/src/index.ts` (`/v1/app/latest`).
The Play build unsubscribes from the update topics.*

## 9.4 Backups

Weekly, `backup.yml` exports the live database (`wrangler d1 export`), encrypts it with AES-256 (the repo is public)
and keeps it as a 30-day artifact. D1 Time Travel adds point-in-time restores on top. The restore steps are in the
workflow's header comment.

## 9.5 Secrets

All secrets live in GitHub Actions secrets and are copied into the Worker by the deploy job; none are in the repo.
| Secret | Used for |
| --- | --- |
| `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` | deploy, migrations, backups, the release's D1 record |
| `RESEND_API_KEY` | email sign-in codes |
| `ADMIN_IDS` | the admin's account (reports, feedback, old-app import) |
| `FCM_SERVICE_ACCOUNT`, `GOOGLE_SERVICES_JSON` | push (server side, app side) |
| upload key, `PLAY_SERVICE_ACCOUNT_JSON` | signing the APK / AAB, uploading to Play |
| `BACKUP_PASSPHRASE` | encrypting backups |

*Drawn from: `.github/workflows/ci.yml` (deploy steps), `release.yml`, `backup.yml`.*
