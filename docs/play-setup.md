# Google Play setup (checked 2026-12-02, [Danial · Release])

Package `com.mafiadealer.game` · Play app "Mafia Dealer" (Game, Free) · Play developer account "Hokan's Games".

## What is connected, and where

| Link | State (2026-12-02) |
|---|---|
| Play account (address kept out of this public repo) → Google Cloud / Firebase project `mafia-dealer-game` (number 347831426258) | ✅ Owner in IAM . Opens both the Firebase and the Cloud console. |
| Project owner `alhassan.hokan@gmail.com` | ✅ Owner |
| Firebase Android app `com.mafiadealer.game` (app id `1:347831426258:android:c6722d717571003b9c210b`) | ✅ One fingerprint: **SHA-1 `CA:44:FD:43:46:80:A8:17:63:58:38:83:30:C8:1E:6F:0A:8C:FA:AB`** = our upload key (`CN=Mafia Dealer`). No SHA-256 there. |
| OAuth clients (Cloud → Credentials) | ✅ "mafia dealer" Android client (`347831426258-b2vm…`) and Web client (`347831426258-e0gu…`). The Web id is `GOOGLE_CLIENT_IDS` in `server/wrangler.jsonc` and the GitHub variable `GOOGLE_SERVER_CLIENT_ID` (the app's `serverClientId`). |
| Google Play Android Developer API | ✅ Enabled in `mafia-dealer-game` |
| Service account `play-publisher@mafia-dealer-game.iam.gserviceaccount.com` | ✅ No Cloud roles. One key in use (`a598d41b84c6…`, made 2026-12-02) for the GitHub secret. The three unused keys from 2026-12-01 were deleted on 2026-12-02; this is its only key. |
| Play Console → Users and permissions | ✅ `play-publisher@…` invited, active, not an admin. Mafia Dealer only: View app information, View app quality information (read-only), Release apps to testing tracks. |
| Upload key (signs every build, CI and local) | `ANDROID_KEYSTORE_B64` / `ANDROID_KEYSTORE_PASSWORD`; locally `C:/Users/WGN/.android-keys/mafia-dealer-upload.jks`, alias `upload` |

## GitHub secrets (names only)
`ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `GOOGLE_SERVICES_JSON`, `FCM_SERVICE_ACCOUNT`, `CLOUDFLARE_API_TOKEN`,
`CLOUDFLARE_ACCOUNT_ID`, `ADMIN_IDS`, **`PLAY_SERVICE_ACCOUNT_JSON`** (new, 2026-12-02). Variable: `GOOGLE_SERVER_CLIENT_ID`.

## App signing: Option 1, Play signs with **our existing key** (Alhassan, 2026-12-02) ✅ done
- **Done 2026-12-02:** Play's app signing key now reads SHA-1 `CA:44:FD:…:FA:AB` and SHA-256
  `06:98:D5:CC:B0:D8:AE:45:1B:EB:C8:FD:5B:8C:04:3C:1A:5A:C5:B6:0F:34:95:53:BD:4F:6B:74:7A:35:C0:0C`. These are
  the same as the upload key, so Firebase and the OAuth client need no change.
- Why: Google sign-in checks the SHA-1 of the key that signs the installed app. With our key, Play installs keep
  `CA:44:FD…`, which Firebase and the Android OAuth client already know. Also, the GitHub APK and the Play build can
  update each other.
- Found: Play had already set up a **Google-generated** key on 2026-12-01 (SHA-1 `34:C3:2F:9A:5A:E2:1F:77:58:96:74:E1:48:3D:91:E6:03:D9:4E:52`).
  No bundle was uploaded yet, so it can still be swapped.
- Steps (only he can do them; the keystore and its password never leave his machine):
  1. Play Console → Mafia Dealer → Test and release → App integrity → **Play app signing** → Change key → Change app
     signing key → **Export and upload a key from Java keystore** → accept the Play app signing terms.
  2. From that page, download `pepk.jar` and the encryption public key. Then run the command Play shows. For our
     keystore it is roughly the following (the page's exact flags win):
     `java -jar pepk.jar --keystore=C:/Users/WGN/.android-keys/mafia-dealer-upload.jks --alias=upload --output=mafia-dealer-signing.zip --include-cert --rsa-aes-encryption --encryption-key-path=encryption_public_key.pem`
  3. Upload `mafia-dealer-signing.zip` there and Save. **This is the irreversible step.**
  4. Check: App integrity's app signing SHA-1 must read `CA:44:FD:…:FA:AB`. Then delete the zip.
- If the signing key ever differs from `CA:44…`: add Play's SHA-1 and SHA-256 to the Firebase Android app (keep the
  old ones), download the new `google-services.json` and update `GOOGLE_SERVICES_JSON`.

## The release workflow (`.github/workflows/release.yml`)
- Still builds the split APKs for the GitHub release (self-update stays on there).
- Also builds an **AAB** with the same version, build number and dart-defines, plus `SELF_UPDATE=false`. It is kept
  as the run's artifact `play-aab-<version>-b<build>`, not as a release asset (the app's update check reads the assets).
- The AAB's version code is **build + 5000**: `--split-per-abi` gives the APKs 1000..4000 + build (arm64 phones
  with 1.6.0 hold 102027), and Play only updates to a higher code. `BUILD` (what app and server compare) is unchanged.
- Last step: uploads the AAB to the **closed testing (alpha)** track as `play-publisher`. Skipped when
  `PLAY_SERVICE_ACCOUNT_JSON` is empty. It runs after the GitHub release, server record and push, so a Play
  problem never blocks those.

## In-app updates (1.7.3, [Quin Q9])
From 1.7.3 the Play build asks Google Play for a newer version on each cold start (Home only, never over a room) and
opens Google's full-screen update. "Not now" is asked again a day later. **1.7.3 itself still reaches testers the old
way** (Play's auto-update or the store page); every later version arrives inside the app.

To try it for real (only a Play install can):
0. On the test phone: Play Store → Settings → About → tap "Play Store version" 7 times → General → turn on **Internal
   app sharing**. Both builds below must come from sharing links (they're signed with Play's sharing key): a closed-track
   install can't be updated by one.
1. Play Console → Setup → **Internal app sharing**: upload the 1.7.3 AAB and install it from its link on a test phone.
2. Upload a higher version code (any later AAB) the same way. **Open its link without installing**: the phone now
   knows a newer version exists.
3. Open Mafia Dealer from the launcher: Google's update screen should appear on Home. Try "not now", accept, Home
   pressed during the download, and the app killed mid-download.
On the closed track, Play can take hours after a rollout before it reports the update.

## The first upload must be manual (Play refuses API uploads before it)
1. Run Actions → Release (or build locally: `flutter build appbundle --release --dart-define=SELF_UPDATE=false` plus
   the defines in `release.yml`). Download the `play-aab-…` artifact from the run page.
   - On that first run the Play step will fail: expected.
2. Optional, same day: Testing → **Internal testing** → new release with the `.aab`, only him as tester, to check the
   update over the GitHub install. An internal tester must leave that test to get the closed one.
3. Testing → **Closed testing - Alpha** → Create new release → the same `.aab` (Add from library) → send for review.
4. From then on, every Release run uploads to the closed track by itself.

## Still open in Play Console (only he can do these)
- [x] App signing: the PEPK step above (Option 1), done 2026-12-02.
- [x] Store listing **text**, English (en-US, default) and Arabic (ar): name, short and full description. Saved
      as a draft on 2026-12-02. Name: "Mafia Dealer: Party Game" / "Mafia Dealer: لعبة المافيا".
- [x] Store listing **graphics** uploaded 2026-12-03 (default listing; the Arabic listing uses them): icon 512,
      feature graphic 1024×500, 6 phone screenshots 1080×1920 (English captions; the stats screen was left out
      because it shows real players' names). Source PNGs: `Downloads/MafiaDealer-Play-graphics/`.
- [x] **Store settings**: Game → Board; contact email alhassan.hokan@gmail.com.
- [x] **Privacy policy** `https://github.com/Al7assan1999/mafia-dealer-game/blob/main/docs/privacy-policy.md` and
      **account deletion** `…/docs/delete-account.md`, both live since commit `e0daa11` (2026-12-02).
- [x] **Data safety** answered (draft): collected, not shared, encrypted in transit, accounts by email code + Google;
      name, email, user IDs (app functionality + account management); in-app messages, photos, other user content
      (feedback), other actions (game records), device IDs (push token) (app functionality); all optional because
      offline play needs no account. Play accepts it only after Target audience, then press Save on its Preview.
      **1.7.4 (voice messages):** add Audio → Voice or sound recordings: collected, not shared, optional, not
      ephemeral (kept in the room until it closes; a reported one with the report), app functionality. The app now
      asks for RECORD_AUDIO (merged from the `record` plugin).
- [x] **Content rating** (IARC terms agreed, his OK 2026-12-03): PEGI 7, ESRB Everyone 10+, USK 6, Saudi Arabia 16,
      rest of world 7+. Answers: violence referred to in text only (realistic setting, no blood), dark overtones,
      users interact (chat) with block, report and moderation, nothing else.
- [x] **Sign-in details** (App access): the reviewer account (address only in Play Console) (2-step off), saved 2026-12-03.
- [x] **Target audience**: 13+; data safety saved. The dashboard's "Finish setting up" is complete.
- [x] **Closed testing countries**: all 178 targeted, 0 not targeted (checked in Play 2026-12-03).
- [x] Ads (no), Advertising ID (no), government (no), financial (none), health (none).
- [x] **App changes for the Play build** (2026-12-03, not committed):
      - `release.yml` removes `REQUEST_INSTALL_PACKAGES` from the manifest before `flutter build appbundle`
        (the APKs keep it for GitHub self-update); the step fails if that line ever moves;
      - Settings → More has a "Privacy policy" row (`sPrivacy`, EN/AR) opening the policy;
        test `app/test/play_privacy_test.dart`.
      - After the first upload Play asks about `FOREGROUND_SERVICE_CONNECTED_DEVICE` (Wi‑Fi hosting): describe it
        and add a short video.
- [x] **Foreground service declaration** (Wi‑Fi hosting) done, with the video on his Drive (keep it shared).
- [ ] **Closed test with 12+ testers for 14 days in a row** before production can be requested (personal account
      rule). Status 2026-12-03:
      - Closed testing - Alpha is Active with release 1.7.0 (100029, code 105029), approved and published
        (submissions 1 and 2). It was uploaded by hand: release run #29 (`play_only`) is red only because the Play
        step was refused while the app was a draft. Do not re-run it.
      - Internal test: updating over the GitHub install worked on his phone.
      - Testers: lists "Closed test friends" (17, includes him) and "me"; the addresses live only in Play Console.
        The dashboard now shows "12 testers opted in" as done; only "run for 14 days" is left, then **Apply for
        production**. Do not pause the track or remove testers meanwhile.
      - Opt-in link: https://play.google.com/apps/testing/com.mafiadealer.game
- [ ] The automatic upload to the closed track is not proven yet (first normal Release run after this). If it fails,
      download the `play-aab` artifact and upload it by hand.
- Play build (next small release): Home's footer has no "Check for updates", and the app leaves the `updates_en` /
  `updates_ar` topics on start (a phone that moved over from the GitHub APK would otherwise hear "new version"
  before Play has it). Tests: `app/test/s25_play_test.dart`.
- Wi‑Fi hosting shows the Wi‑Fi / hotspot address first and never a VPN's (`rankAddresses` in `lan.dart`).
- [x] Delete the three unused `play-publisher` keys from 2026-12-01, done 2026-12-02.
