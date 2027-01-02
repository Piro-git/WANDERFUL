# TrailMind archive verification record

Status: **no signed distribution archive has been made, and no build was ever uploaded** (App Store Connect, 2 January 2027)

- [From commit to TestFlight](#from-commit-to-testflight): the two commands
- [Für den Owner](#für-den-owner): was nur der Owner tun kann
- [What can fail at upload](#what-can-fail-at-upload-checked-2-january-2027)
- [Evidence so far](#current-evidence-boundary) and the [checklist](#verification-checklist)

## From commit to TestFlight

`scripts/release-archive.sh` has one command that builds and a separate one that
uploads. Its logic is tested with a fake `xcodebuild`
(`zsh scripts/test-release-archive.sh`). **The real archive, export and upload
are still untested.**

1. Decide the release: switches on, `ResearchDeployment.json` filled and
   generated, build number raised in the project **and** in
   `scripts/release-contract.json`. Commit and push.
2. Add the build number to `APP_ATTEST_ALLOWED_BUNDLE_VERSIONS` in the backend.
   Otherwise the backend rejects that build.
3. Use a separate clean checkout of that commit. Ignored files such as
   `Configuration/PersonalTest.xcconfig` stop the script on purpose.
4. Look up the highest build number in App Store Connect > TestFlight. Use
   `none` while there is no build.
5. Check only. This builds nothing:

   ```sh
   scripts/release-archive.sh check --commit <sha> --last-uploaded-build none
   ```

6. Archive, export, verify. This uploads nothing, but Xcode may create Apple's
   distribution certificate and an App Store profile in the paid team:

   ```sh
   scripts/release-archive.sh archive --commit <sha> --last-uploaded-build none
   ```

7. Create the privacy report by hand, because Apple documents only the Organizer
   for it: `open <release folder>/TrailMind.xcarchive`, then Control-click the
   archive and choose **Generate Privacy Report**. Save it in the release folder.
8. Upload after the owner agreed to this exact build:

   ```sh
   scripts/release-archive.sh upload --release-dir <release folder> --confirm-upload "1.0 (1)"
   ```

Each release gets its own folder under `~/Wanderful-Releases`, outside Git:
archive with dSYMs, IPA, verifier report, privacy manifests, logs, `receipt.json`
and later `upload-receipt.json`. Keep the folder of every uploaded build. The
dSYMs are needed to read crash reports. Logs can contain account details, so do
not share them.

**What is verified.** With automatic signing the raw archive carries a development
signature, and Xcode signs for distribution while exporting. The script therefore
runs the verifier on the app inside the exported IPA.

**Sign-in.** Without options the script uses the account from Xcode. For an App
Store Connect API key add `--api-key-path`, `--api-key-id` and `--api-issuer-id`
to `archive` and `upload`. With a key, `altool` uploads exactly the verified IPA.
With the Xcode account, Xcode exports the same archive again and uploads that
result, so its signature is new.

**Trying the signing early.** `archive … --rehearsal` turns missing release
switches into notes. All other checks still apply. Such a build can never be
uploaded with the script. The 10 GB disk limit is an estimate. A Debug device
build took 1.3 GB, a Release archive has not been measured.

## Für den Owner

Nur diese Schritte brauchen dich. Den Rest erledigt ein Agent.

**1. Xcode mit dem bezahlten Account verbinden (empfohlen)**

1. Xcode öffnen, oben in der Menüleiste **Xcode > Settings**, dann **Apple Accounts**.
2. Deinen Account anklicken und rechts das Team ansehen. Hinter deinem Namen darf
   **nicht** „(Personal Team)“ stehen. Xcode hatte dein Team am 2. Januar noch
   als kostenloses Team gespeichert.
3. Steht es dort, den Account mit **–** entfernen und mit **+** neu anmelden.
   Passwort und Bestätigungscode gibst du nur in Xcode ein.
4. Fragt der Mac beim Bauen nach dem Schlüsselbund, dein Mac-Passwort eingeben
   und **Immer erlauben** wählen.

**2. Nur wenn Schritt 1 nicht klappt: einen API-Schlüssel anlegen**

1. [App Store Connect](https://appstoreconnect.apple.com) öffnen, **Users and Access**, Reiter **Integrations**.
2. Links **App Store Connect API**, dann **Team Keys**. Beim ersten Mal den Zugang anfordern.
3. **Generate API Key** oder **+**, Name „Wanderful Upload“, bei **Access** die Rolle **Admin**, dann **Generate**.
4. **Download API Key** anklicken. Das geht nur einmal.
5. Die Datei außerhalb des Projekts ablegen und nie verschicken. Dem Agent nur
   Dateipfad, Key ID und Issuer ID nennen.

Ein Admin-Schlüssel darf fast alles im Account. Nach dem Start kannst du ihn an
derselben Stelle widerrufen.

**3. Freigeben**

- Einmal erlauben, dass Xcode das Vertriebszertifikat und das App-Store-Profil anlegt.
- Jeden Upload einzeln freigeben, mit Version und Build-Nummer.
- Danach auf die E-Mail von Apple warten und den Build in TestFlight installieren.

Grundlage, gelesen am 2. Januar 2027: Apples Seiten zu
[Apple Accounts in Xcode](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices),
[Team und „Personal Team“](https://help.apple.com/xcode/mac/current/en.lproj/devaf282080a.html) (ältere Hilfe, Beschriftungen können abweichen),
[API-Schlüsseln](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)
und [Rollen](https://developer.apple.com/help/account/access/roles/). Dass ein
Schlüssel für diese Signierung die Rolle Admin braucht, steht in
[Apples Entwicklerforum](https://developer.apple.com/forums/thread/698117), nicht in der Anleitung.

## What can fail at upload (checked 2 January 2027)

| Topic | Finding | State |
|---|---|---|
| Xcode 26.5, iOS SDK 26.5 | Accepted now: since 28 April 2026 Apple requires [Xcode 26 or later](https://developer.apple.com/news/upcoming-requirements/). From [April 2027](https://developer.apple.com/app-store/submitting/) it requires the iOS 27 SDK. The script enforces this from 1 April | OK until the end of March |
| Camera and photo texts | SuperwallKit 4.16.1 uses `AVCaptureDevice` and `PHPhotoLibrary`, and the phone build of 2 January links both. `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` are missing. Apple can reject such a build after upload (ITMS-90683). Add both texts in English and German to the Info.plist, `InfoPlist.xcstrings` and the release contract together, because the verifier demands an exact match | **Fix before the first upload** |
| App ID | `app.getwanderful.ios` in team `8H37XAAK9S` has App Attest, WeatherKit, Sign in with Apple (primary), In-App Purchase and Maps. This covers all three Release entitlements | OK |
| Distribution signing | No distribution certificate on this Mac. Xcode can use a [cloud-managed one](https://developer.apple.com/help/account/certificates/cloud-managed-certificates) for the Account Holder or an Admin | Untested |
| Release switches | Six switches, the backend address and the Superwall key are still off or empty. The script and the verifier refuse such a build | Expected |
| Build number | Project and contract both say 1, and no build exists, so 1 is free. The backend example allows only build 1 | Raise together |
| Existing permission texts | Location, microphone and speech exist in English and German | OK |
| Background mode | Only `location`, without Always access. App Review needs a way to see it work | Explain in the review notes |
| Icon | 1024 × 1024, no transparency, light, dark and tinted | OK |
| Privacy manifests | App, SuperwallKit and Swift Crypto are in the phone build. None of these packages is on [Apple's list](https://developer.apple.com/support/third-party-SDK-requirements/) by name. The Swift Crypto BoringSSL part, which would be, is not in the build | OK, confirm in the report |
| Export compliance | `ITSAppUsesNonExemptEncryption` is `false`. The app uses HTTPS and Apple CryptoKit, which Apple [typically treats as exempt](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations) | OK |
| Test code | Every file in `TrailMind/Testing` and every launch argument sits behind `#if DEBUG`. Release does not set `DEBUG`. Four empty `WANDERFUL_PERSONAL_TEST_*` and `WANDERFUL_OWNER_ACCESS_*` keys remain in the Info.plist. The script refuses values in them | OK |

## Current evidence boundary

Both Debug and Release compiled for the simulator. The Release app passed the
language selection, relaunch and public link checks. Three StoreKit unit tests
failed on iOS 26.5 on both `main` and the candidate. Confirm purchase, expiry,
revocation and restoration before selecting a distribution build.

An unsigned generic-iOS-device archive/composition pass also succeeded. It is useful evidence that the app and its resources can be composed for a device destination, including the current privacy manifest and iPhone-only portrait configuration. Because code signing was disabled, it is **not** distribution, entitlement, App Attest, Organizer validation, upload, or App Store proof.

No evidence currently proves:

- a signed App Store/Ad Hoc distribution `.xcarchive`;
- distribution signing or provisioning;
- final embedded application identifier/team identifier;
- production App Attest operation on a physical iPhone or TestFlight;
- Organizer validation/upload;
- an Xcode-generated privacy report;
- App Store Connect processing;
- absence of credentials/debug content in the exact signed archive.

Xcode Organizer's privacy report has not been generated.

## Release interface checks

Set `SIMULATOR_UDID` to an iPhone simulator with no saved onboarding
progress. Let first boot finish and wait for any system setup notifications
to clear. The two selected tests use the Release app, keep their screenshots
in the local test result and leave language and onboarding preferences on the
simulator.

```sh
xcodebuild -project TrailMind.xcodeproj -scheme 'TrailMind Release Checks' \
  -configuration Release -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -onlyUsePackageVersionsFromResolvedFile -parallel-testing-enabled NO test
```

Check that both tests pass. They cover language selection, a normal relaunch,
and access to the privacy policy, support site and Terms in English and German.
They inspect the controls without opening a browser. Open each destination
on TestFlight to confirm the published content. Use the regular `TrailMind`
scheme for the archive.

## Automated fail-closed verifier

The repository provides two deliberately non-interchangeable modes:

```sh
scripts/verify-release-artifact.sh simulator-app /path/to/TrailMind.app
scripts/verify-release-artifact.sh distribution-signed-archive /path/to/TrailMind.xcarchive
```

`simulator-app` checks Release composition without claiming device signing or App Store readiness. `distribution-signed-archive` is intentionally stricter: it accepts only an app that is already signed with Apple Distribution and an App Store distribution profile. It refuses the raw automatic-signing archive. `scripts/release-archive.sh` therefore hands it the exported app.

### V1 submission configuration (2026-12-24)

Both modes reject the current prelaunch defaults. Check all of the following
against the exact artifact intended for review.

- `feature_flag_contract` requires `REMOTE_INTENT_ENABLED`,
  `RESEARCH_GUIDED_PLANNING_ENABLED`, `SUPERWALL_ENABLED`, `ROUTE_WEATHER_ENABLED`,
  `WANDERFUL_ACCOUNT_ENABLED` and `WANDERFUL_APPLE_SIGN_IN_ENABLED` on.
  Keep native StoreKit, direct routing and development overrides off.
- `service_configuration_contract` requires `https://api.getwanderful.app/`.
  Apple sign-in uses that backend. Leave the separate Supabase client settings
  and native StoreKit product identifiers empty.
- `production_backend_identity` looks for the exact hostname in executable
  strings. A personal lane, a misleading suffix or a temporary URL cannot qualify.
  A matching string alone cannot prove the connection. Verify the generated configuration with
  `node backend/scripts/configure-research-app.js --check` and test a real request
  using production App Attest on TestFlight.
- `monetization_configuration_contract` checks the public Superwall key format.
  Confirm the actual app, products and campaign with a sandbox purchase and restore.
- `entitlement_contract` requires WeatherKit and Sign in with Apple (Default)
  in the signed app. The provisioning profile must allow both. The signed
  app's App Attest environment must be `production`. Apple's profile can
  authorize that environment individually or in an array of allowed values.
- Check the privacy manifest includes User ID linked for App Functionality.
  Reconcile the archive privacy report with the actual requests and disclosures.

### Local verification on 2026-12-26

Xcode 26.5 (17F42) built the app at `a322bde` and the verifier rejected the
checked-in defaults as expected. A separate copy of `5d8d247` (the same code
and a handoff update) used a sample SDK key and a generated test configuration
for the required hostname. No provider was verified. Neither rehearsal
artifact was launched, signed for distribution or uploaded.

| Artifact | Checks passed | What blocked approval |
| --- | --- | --- |
| Release simulator, checked-in defaults | 43 of 47 | Feature flags, service configuration, subscription configuration and compiled backend identity |
| Isolated simulator rehearsal | 47 of 47 | No static findings. Provider access and billing still need live evidence. |
| Isolated device archive with signing disabled | 45 of 50 | Signature integrity, signing identity, entitlements, provisioning profile and final signature recheck |

All three had the expected English and German permission strings, the app,
SuperwallKit and Swift Crypto privacy manifests, and no embedded test catalog
or XCTest bundle. Use a new report from the actual signed candidate for the
checklist below.

Historical evidence (July 2026, before these gates):

- verifier self-tests: 22 isolated adversarial cases plus stale-report recovery passed;
- fresh Release Simulator app: 36 checks passed, 0 failed;
- unsigned generic-device archive: 34 checks passed, while strict mode failed the five expected signing, identity, entitlement, provisioning, and final-signature gates.

A passing simulator report or an expected unsigned-archive failure is not distribution proof. Update `scripts/release-contract.json` whenever the version, build, endpoint, permissions, device surface, or privacy declaration changes.

## Candidate identity

Complete this for every release candidate:

| Field | Value |
|---|---|
| Git commit | **[UNRESOLVED]** |
| Branch/tag | **[UNRESOLVED]** |
| Xcode version/build | **[UNRESOLVED]** |
| macOS build host | **[UNRESOLVED]** |
| Scheme/configuration | `TrailMind` / `Release` |
| Marketing/build version | **[UNRESOLVED]** |
| Bundle ID | `app.getwanderful.ios` |
| Team ID | **[UNRESOLVED]** |
| Archive path | **[UNRESOLVED]** |
| Archive SHA-256 | **[UNRESOLVED]** |
| Privacy report path/SHA-256 | **[UNRESOLVED]** |
| Reviewer/date | **[UNRESOLVED]** |

## Verification checklist

### Source and deterministic checks

- [ ] Clean tracked worktree at the recorded commit; unrelated local files excluded.
- [ ] `git diff --check` clean.
- [ ] Complete Swift unit suite passes; live-provider skips are reported separately, not counted as provider proof.
- [ ] Complete deterministic UI suite passes.
- [ ] Backend suite passes.
- [ ] Real PostgreSQL integration suite passes against a disposable database.
- [ ] Evaluation-harness self-tests pass.
- [ ] Protected 40-intent and 20-route live baselines execute with zero skips and recorded summaries.
- [ ] Release Simulator build/install/launch passes after all release-source changes.

### Archive and signing

- [ ] Archive uses a generic iOS device, not a Simulator destination.
- [ ] Organizer identifies it as an iOS app archive.
- [ ] Distribution certificate and provisioning profile belong to the final team.
- [ ] Embedded bundle ID, application identifier, Team ID, version, and build are exact.
- [ ] Release entitlement is `com.apple.developer.devicecheck.appattest-environment = production`.
- [ ] No Debug entitlement, insecure loopback authorization, test entitlement, or test runner is embedded.
- [ ] App is iPhone-only and portrait-only.
- [ ] Minimum OS and supported platforms match the [release contract](../../scripts/release-contract.json).

### Bundle contents

- [ ] `PrivacyInfo.xcprivacy` exists and parses.
- [ ] Privacy manifest contains only the reviewed required-reason and collected-data declarations.
- [ ] Info plist has the exact microphone, Speech and When In Use location disclosures from `scripts/release-contract.json`, the `location` background mode, and no Always-location key.
- [ ] No `NSAllowsLocalNetworking` or arbitrary-load exception.
- [ ] No `Local.xcconfig`, `.env`, provider key, database URL, signing secret, token, fixture prompt, mock route catalogue, XCTest bundle, or UI-test launch hook.
- [ ] App icon and launch assets are final.
- [ ] Provider attribution links and About copy are present.

Secret scanning must report only file names/rules and redacted findings; it must never print secret values into release logs.

### Privacy report and traffic

- [ ] Generate Xcode's privacy report from the exact archive.
- [ ] Reconcile every accessed API, collected data type, SDK, and tracking-domain result.
- [ ] Compare observed release traffic with [V1 App Privacy](APP_STORE_SUBMISSION_V1.md#3-app-privacy-nutrition-label) and the [App Attest retention rules](../handoff/app-attest-retention.md).
- [ ] Confirm the Release executable has no `RemoteWithLocalFallbackIntentParsingProvider` marker. Both research flags must be true. Never ship a personal or owner credential.
- [ ] Confirm a request or its contents reach no planning service before explicit consent. Verify turning off permission blocks follow-ups and retries until the next opt-in.
- [ ] After opt-in, verify the expected request goes through the qualified public backend. Review the data shared with Google Gemini, research and routing services, including the prompt and location. Reject direct app-to-GraphHopper traffic.
- [ ] Check Apple Speech, image sources, map traffic and Superwall separately. Verify no raw audio reaches the backend and no event tracking or ad attribution is active.
- [ ] Confirm production logs do not retain prompts, exact coordinates, credentials, tokens, assertions, or raw provider bodies.
- [ ] Reconcile App Privacy answers and the public policy.

Apple documents privacy-report generation in [Describing data use in privacy manifests](https://developer.apple.com/documentation/bundleresources/describing-data-use-in-privacy-manifests).

### Device and TestFlight

- [ ] Signed physical-device text point-to-point and loop journeys pass.
- [ ] Skip account setup, then sign in with Apple, sign out and sign in again. From Profile, delete only the disposable Wanderful test account with fresh Apple confirmation. Leave the Apple Account intact. Confirm grant revocation and check local routes remain available.
- [ ] Check the weather tile, forecast sheet and packing list on TestFlight. Verify the Apple Weather marks and source links, a changed start time, offline recovery and unavailable forecasts.
- [ ] Voice grant/deny/revoke/interruption behavior passes on hardware.
- [ ] Confirm one free route, Keychain persistence, an active subscription, an expired or revoked subscription, trial eligibility, price retry, cancellation, restore and subscription management. Verify both registered product IDs and both languages.
- [ ] Test precise and reduced location, screen lock, background updates, pause, end and manual resume near a real start. Confirm updates stop after pause and end.
- [ ] Save/relaunch/reopen/delete-all and backup exclusion are observed on an installed build.
- [ ] GPX opens successfully in at least one independent third-party GPX consumer.
- [ ] Production App Attest registration, assertion counter, session, replay rejection, expiry, and recovery pass on TestFlight.
- [ ] Poor network, cancellation, backend outage, GraphHopper failure, and no-route recovery remain truthful.
- [ ] Accessibility/device matrix passes for the declared iPhones.

### App Store processing

- [ ] Archive validates in Organizer.
- [ ] Upload succeeds and Apple processing completes without unresolved warning.
- [ ] Export-compliance response is recorded.
- [ ] TestFlight build status is ready and the intended tester group can install it.
- [ ] App Review information, privacy policy URL, support URL, screenshots, and App Privacy details are attached to this exact build.

## Result

Release decision: **NO-GO pending the unchecked evidence above.**

Simulator success is valuable but must never be entered here as signed-archive, privacy-report, provider, PostgreSQL, TestFlight, or App Store proof.
