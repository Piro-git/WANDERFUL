# Wanderful App Review preparation

Continued on `codex/app-review-phase1` from `7553371` for [PR #89](https://github.com/Piro-git/WANDERFUL/pull/89).
The owner approved locally verified merges and the automatic deployments, plus
one private Superwall upload. No paid services, contracts, account changes,
production database work, campaign activation or App Store submission.

## Release decisions

- The [submission pack](../release/APP_STORE_SUBMISSION_V1.md) is the current
  source for store copy, Apple references, review steps and outstanding gates.
  Run `python3 scripts/app-store-copy.py` to validate 33 fields offline. Add
  `--output /path/to/new-directory` to export the manual-entry drafts, including
  TestFlight instructions. Primary language is assumed to be US English with
  German localization. The owner must confirm name, rights, territories,
  copyright holder, review contact and beta feedback address.
- The artifact verifier requires public planning at `https://api.getwanderful.app/`,
  matching compiled identity and Superwall. Keep the actual release defaults
  disabled until that service and App Attest are verified. No personal lane,
  alternate native catalog or account screens. Weather remains planned for V1.
  Keep the Release entitlement and flag off until the capability is available,
  then update provisioning, the verifier and both policies together.
- Permission version 2 names Google Gemini and includes the existing 18+ rule.
  It prompts older grants again and stores no birth date. This is a self-declaration.
  Verify provider age requirements separately. Both policy languages cover
  search grounding retention, current service terms and Superwall processing.
- Only a current `wanderful_premium` entitlement grants subscriber access locally,
  including active billing grace. Missing prices can be retried without buying.
  Weekly fixtures now use 5.99. The annual offer is 39.99 with an eligible 7-day
  trial. Actual billing comes from the store. Dark-mode native purchase labels
  use a high-contrast adaptive color.
- Superwall code paywall **302366 version 4** was uploaded privately. Its snapshot
  matched the local build and lock. Campaign 107450 and its audience remain off
  and still reference 267685. No onboarding campaign. App Store Connect is
  disconnected. Do not publish, switch or activate the campaign without approval.
- The optional outdoor research repository now binds the nine arguments required
  by the V1 database function. The standalone query still uses ten. No migration.
  Backend fixture paths with spaces now use `fileURLToPath`.
- Follow-up report checks, photo lookups and optional packing suggestions check
  permission before sending data. Revoking permission leaves local saved content
  available. The website and in-app disclosures cover these paths in both
  languages. The public preflight also checks the packing endpoint switch.
- The Superwall language follows the in-app choice. Compact layouts give the
  composer, large text and route actions more space. Guidance explains background
  updates and has German status messages. The weather tile, forecast and packing
  list share a source link and withhold uncredited or expired measurements.
  Missing local coverage uses a question mark in place of a checkmark.
- Route Guidance keeps the location and legal link clear of warnings and
  controls. The 3D preview reserves the space for its controls too. Static
  snapshots are pages of the card carousel. Only the interactive detail map
  stays mounted to preserve its camera and selected stop.
- The inactive account flow fails cleanly when no active window can present
  the Apple dialog. It no longer creates a window detached from its scene.
  Accounts remain disabled.
- The public stage keeps Gemini planning, mapped places and direct report
  sources. It omits the experimental Search-to-page reader on initial plans and
  rechecks. Public rechecks omit stop names, source links and stop identifiers.
  An area without a checked source is identified explicitly.

## Verification on 2026-12-14

Compared the branch with `origin/main` at `8bd458c`, including the site changes
from PR #90. All provider and database checks below used local test data.

- Node 22.22.3 on both revisions. Clean install with scripts disabled, build
  (590 checks), 10 route acceptance tests and generated configuration passed.
  The backend had 2,589 passes, 18 skips and no failures on the branch. Main
  had 2,584 passes, 18 skips and three failures in a checkout with spaces.
  Two place pipeline tests and the public configuration CLI now use decoded paths.
- The disposable PostgreSQL 17 and PostGIS instance passed all 56 tests on
  the branch. Main passed 42 and failed 14. The local cluster is stopped.
  Public configuration passed 24 branch checks and 22 main checks. Each
  omitted optional CA material. No live service was qualified.
- The release verifier passed 81 isolated cases plus stale-report recovery on
  the branch and 69 plus recovery on main. The evaluation harness and all 36
  supporting verifier tests passed. Fifty benchmark requests previously
  validated offline in both web-and-map and mapped-places modes.
- Site generation reproduced both tracked sites and all 14 pages passed.
  Superwall clean install, typecheck, locale tests and iOS build passed. The
  private version matched the lock and build again. Campaign and audience
  disabled, Apple Search Ads unconfigured, App Store Connect disconnected.
- Checked all 33 draft fields, rejected malformed copies and verified the
  export preserves owner edits. The private ZIP also includes 27 device checks
  and 25 example requests, all explicitly untested on TestFlight. No field,
  image or build went to Apple.

## Simulator verification, 2026-12-14 to 2026-12-16

Xcode 26.5 built Debug and Release for both revisions. The iPhone 17 Pro
used a local HTTP provider. Results are for local tests only.

| Check | Main at `8bd458c` | Task branch |
| --- | --- | --- |
| iOS 26.5 unit | 1,252 passes, 2 skips, 3 failures | 1,271 passes, same 2 skips and 3 failures |
| Temporary iOS 26.1 unit | Four StoreKit cases passed individually. Full run stopped after repeated Swift aborts. | 1,273 passes, 2 skips and no failures |
| iOS 26.5 offline interface | 88 of 91 passed | 53 critical and 43 other tests passed, including all 91 original cases |
| Release simulator verifier | All 46 earlier checks passed | 43 of 47 passed with prelaunch defaults. See below. |

- Matched all 1,257 original unit test identifiers on iOS 26.5. All 19
  additions passed. The two skips require live evaluation services. The same
  catalog, expiration and revocation tests failed on both revisions. See
  [Apple’s response on the simulator issue](https://developer.apple.com/forums/thread/826971).
  The offline router received both expected requests.
- On iOS 26.1, explicit nonisolated deinitializers address
  [Swift issue 88036](https://github.com/swiftlang/swift/issues/88036)
  while leaving methods and stored properties isolated. A regression checks
  synchronous release within a task-local scope. Cancellation tests wait for
  actual request startup. Expiration waits for StoreKit’s entitlement change
  before a single app reload. Eight focused tests including all four StoreKit
  cases passed three times each. Removed the temporary runtime, exported image
  and all devices it created. Preserved the original iOS 26.5 simulator.
- Fixed the map interaction, large German disclosure and route preference
  checks that failed on main. The 255 associated unit tests and all 13
  required localization cases passed. Improved navigation checks to submit
  once and wait for route results and the loop marker. Reviewed four light,
  dark and large-text captures.
- On iPhone SE, a combined run passed 252 unit and 28 UI tests. The shorter
  welcome text fits above Continue in both languages. Help & legal now comes
  before the long Profile descriptions. Four additional Debug checks passed.
  Early simulator runs missed a tap and a language choice during first boot,
  including an Apple Intelligence notification over the app. After setup, the
  shared `TrailMind Release Checks` scheme passed both tests three times in a
  row. Inspected ten English and German screenshots of onboarding, relaunch,
  Terms, privacy and support. Removed the temporary phones.
- In an interrupted combined rerun, the language selection and photo swipe
  failed intermittently. Updated the tests to check the selected state and
  localized label, hold each tap for 150 ms and use a measured swipe. Both
  passed five consecutive times with a single gesture each.
  The final combined run on December 16 passed all 351 checks without
  skips or retries. Verified the test names against main again. All 96
  offline UI tests, all 255 related unit tests and the localization checks
  passed on the same revision.
- On main, both published privacy policies, Support, the Apple EULA and
  backend health returned HTTP 200. No staging proof or store screenshots
  were produced.

## Artifact checks on 2026-12-15

- The real Release simulator build passed 43 of 47 checks. The expected
  failures cover launch flags, service configuration, subscription settings
  and compiled backend identity. Leave those checks in place.
- An isolated copy with a sample SDK key and a synthetic deployment identity
  passed all 47 simulator checks. Its unsigned generic iOS archive built and
  passed 45 of 50. Only the two signature checks, signing identity,
  entitlements and profile checks blocked it. Neither artifact was launched
  or uploaded. The actual app configuration did not change.
- All three passed the research bundle inspection. Both languages included
  all three permission descriptions. The app, SuperwallKit and Swift Crypto
  privacy manifests parsed. No local StoreKit catalog or test bundle shipped.
  No signing, App Attest, Organizer, TestFlight or commercial evidence is implied.

## Remaining acceptance

Keep the app out of submission until the public service, paid commercial
rights, signed build, agreements, names and App Privacy answers are confirmed.
Use the exact TestFlight build for voice, background guidance, public requests,
both purchase paths, billing lifecycle, restores, price retry, review examples
and screenshots. See
[archive verification](../release/ARCHIVE_VERIFICATION.md) and the [route
checks](../release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md). Fetch the latest branch
or merged main before continuing.
