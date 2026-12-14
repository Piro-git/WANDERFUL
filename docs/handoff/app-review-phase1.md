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
  list share a source link and withhold measurements without attribution.
- The public stage keeps Gemini planning, mapped places and direct report
  sources. It omits the experimental Search-to-page reader on initial plans and
  rechecks. Public rechecks omit stop names, source links and stop identifiers.
  An area without a checked source is identified explicitly.

## Local evidence on 2026-12-12

- Xcode 26.5, iPhone 17 Pro simulator 26.5. Debug and Release compiled on the
  branch and main. Branch unit run with a local HTTP stub had 1,257 passes,
  two live-provider skips and three StoreKit failures. The stub confirmed both
  expected routing calls. Main had 1,251 passes, three skips including the
  opt-in stub, and the same three failures. First branch run without the stub
  had 1,256 passes. The catalog fixture passes, but the runtime cannot save the
  StoreKit test configuration. The empty catalog and two `notEntitled` errors
  reproduced on a new simulator. See [Apple Developer Forums](https://developer.apple.com/forums/thread/826971).
- All 20 affected UI tests passed on both revisions. Both price and accessibility
  tests passed again after adjusting the native fixture. The screenshot confirmed
  the new prices and dark foreground. The native test catalog is separate from
  a live Superwall and App Store transaction.
- Release verifier self-tests passed on the branch (81 cases plus stale-report
  recovery) and main (69 plus recovery). The old verifier accepted disabled
  settings on main. The new one blocked the prelaunch Release simulator app on
  precisely the four expected flag, service, monetization and compiled-host checks.
- Node 22.22.3 clean install, build, acceptance (10/10), generated configuration
  and synthetic public-service preflight passed on both versions. Backend tests
  passed 2,588 on branch and 2,587 on main with 18 skips on each. A disposable
  PostgreSQL 17 and PostGIS instance passed all 56 integration cases on branch.
  Fourteen failed on main. Fifty benchmark requests validated offline in both
  web-and-map and mapped-places modes. No provider or production data used.
- Superwall clean install, typecheck, both locale test suites and build passed.
  Site regeneration matched and all 14 pages passed on both versions. Draft
  export and negative tests, evaluation harness and 36 supporting verifier
  tests passed. No live route or screenshot is claimed by this evidence.

## Follow-up verification on 2026-12-14

- Rechecked Superwall version 4, local lock, disabled placement and audience,
  current variant, disabled Apple Search Ads and disconnected store. No new upload.
- Node 22 clean install, build, backend suite, route acceptance and generated
  configuration passed again on both revisions with the counts above. The
  offline public preflight passed 23 checks on the branch and 22 on main with
  one optional CA check skipped on each. Repeated the release verifier suite
  on both revisions with the same results.
- Validated the 33 fields and rejected malformed examples with
  `python3 scripts/test-app-store-copy.py`. The private local ZIP includes 26
  device checks and 25 example requests, all explicitly untested on TestFlight.
  No field, image or build went to Apple.

## Verification in progress

The site-only PR #90 moved main to `8bd458c`. Xcode 26.5 ran 1,257 unit tests on
that revision with the loopback fixture. 1,252 passed, two skipped and the same
three StoreKit tests failed. Both expected route requests reached the stub.
Before a restart the compact simulator passed 165 focused unit tests, the
weather and packing checks, both report prompts, the composer and largest-text
tabs. The map swipe, German safety label and privacy navigation need a repeat.
The updated public source policy and configuration passed 18 focused backend
tests. Keep the PR in draft pending the final local comparison and archive checks.

## Remaining acceptance

Keep the app out of submission until the public service, paid commercial
rights, signed build, agreements, names and App Privacy answers are confirmed.
Use the exact TestFlight build for voice, background guidance, public requests,
both purchase paths, billing lifecycle, restores, price retry, review examples
and screenshots. Repeat StoreKit with a compatible simulator runtime. See
[archive verification](../release/ARCHIVE_VERIFICATION.md) and the [route
checks](../release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md). Fetch the latest branch
or merged main before continuing.
