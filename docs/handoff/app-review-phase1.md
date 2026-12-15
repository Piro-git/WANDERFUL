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

## Simulator verification on 2026-12-14 and 2026-12-15

- Xcode 26.5 with a local HTTP provider. The iPhone 17 Pro on iOS 26.5 ran
  1,257 tests on main. 1,252 passed, two live tests skipped and three StoreKit
  tests failed. The failures reproduced on another simulator. See
  [Apple’s response](https://developer.apple.com/forums/thread/826971).
- With owner approval, used Apple's temporary iOS 26.1 simulator. All four
  StoreKit tests passed on main in isolation. Stopped the full main run after
  repeated Swift runtime aborts, including in the packing store and route gate.
  A cancellation test also timed out before the request started.
- Explicit nonisolated deinitializers keep the affected app classes out of
  [Swift issue 88036](https://github.com/swiftlang/swift/issues/88036)
  on older iOS versions. Method and property access remains actor-isolated.
  A regression releases models synchronously inside a task-local scope.
  Transport tests now wait for a request before cancellation. The expiration
  test independently confirms StoreKit has removed the entitlement before
  asking the app to reload once.
- On 26.1 the branch passed three iterations of eight focused tests, including
  all four StoreKit cases. The full rerun passed 1,273 of 1,275 with only
  the two live evaluation tests skipped. It included all 1,257 original test
  identities and passed every case that crashed, failed or was interrupted
  on main. The stub received two expected requests. The temporary runtime,
  its exported bundle and all its new device records were removed. The prior
  26.5 installation was preserved. No live purchase or sandbox is implied.
- On 26.5 the branch passed 1,270 unit tests. The same two tests were
  skipped and the same three StoreKit cases failed as on main. Compared all
  test identifiers in the two result bundles. All 18 new tests passed.

- On current main, Xcode built Debug and Release for iOS 26.5. With simulator
  signing, all 46 original Release checks passed. The unsigned control failed
  the four signature checks. No simulator result proves distribution signing.
- Main passed 50 critical and 38 of 41 additional offline UI tests. The
  remaining tests missed the detail map, used stale German wording or tapped
  an oversized variant card above the screen. The branch targets the pager
  and the visible portion of the card, and checks the actual German wording.
  On iPhone SE, the photo-to-map interaction passed three consecutive runs
  after the static snapshot moved into the pager. All 19 account tests passed.
- A wider iPhone SE run passed 252 focused unit tests and 26 of 27 UI tests.
  A full swipe in the largest German text test overshot the intended card. Short
  measured drags fixed that. I checked the screenshots and tightened the test
  to require the entire disclosure above both stacked action buttons.
  The final version passed twice in succession.

Keep the PR in draft pending the final UI comparison and archive checks.

## Remaining acceptance

Keep the app out of submission until the public service, paid commercial
rights, signed build, agreements, names and App Privacy answers are confirmed.
Use the exact TestFlight build for voice, background guidance, public requests,
both purchase paths, billing lifecycle, restores, price retry, review examples
and screenshots. See
[archive verification](../release/ARCHIVE_VERIFICATION.md) and the [route
checks](../release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md). Fetch the latest branch
or merged main before continuing.
