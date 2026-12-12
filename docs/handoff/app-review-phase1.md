# Wanderful App Review preparation, phase 1

- Branch `codex/app-review-phase1` from `7553371` on main.
- Local Mac checkpoint for review. No deployment, purchase, dashboard change or submission.
- Goal is to resolve the six repository findings before activating paid services.

## Decisions and changes

- Both artifact checks require the production planning endpoint, compiled host,
  research flags and Superwall configuration. The alternative native catalog,
  accounts and weather stay off. Release and Staging keep production App Attest
  and omit WeatherKit until the capability is ready.
- The English and German offer requires a price before purchase or trial messaging.
  A user can request another presentation of the same route or restore purchases.
  The offer no longer promises a specific planning time.
- Superwall event collection is disabled at configuration. The app and policy
  explain subscription processing separately. The submission pack includes
  reviewer steps, a previously claimed route and current privacy checks.

## Checks

- Debug simulator build passed. On iPhone 17 Pro, iOS 26.5, 1,253 unit tests
  passed, three skipped and three failed. Main reproduced the same catalog
  failure and two StoreKit lifecycle errors (`notEntitled`). Rerun on a newer
  simulator and verify actual purchases on TestFlight.
- All five affected UI tests passed on this branch before the native retry
  callback was added. Those UI tests use the disabled paywall path. On main
  four passed and the German VoiceOver test failed to reach the privacy row.
  The final unit run includes retry and stale callback coverage.
- Release simulator build passed. Its artifact passed 43 checks and failed
  exactly the four expected prelaunch checks for flags, service configuration,
  monetization and compiled production host. Do not submit this build.
- Verifier self-tests passed 78 cases plus stale-report recovery. Main passed
  69 cases plus recovery.
- Superwall clean dependency install, typecheck and both localized DOM tests passed.
- Site generation and 14-page validation passed on the branch and main.
- Node 22 backend clean install and build passed. Both main and a copy of the
  branch changes in a checkout without spaces passed 2,587 tests with 18 skips.
  In the working path with spaces three backend tests failed in placeDiscovery
  and publicLaneConfigDryRun due to URL-encoded paths. No backend code changed.
  Both route acceptance runs passed all 10 tests and generated configuration
  checks passed.

## Next action

Review the draft before merging. See [the submission pack](../release/APP_STORE_SUBMISSION_V1.md)
for the remaining paid service, App Attest, provider privacy, dashboard attribution,
signed archive and device checks. Confirm the gated campaign, missing-price retry,
trial eligibility, purchase, restore and both sample prompts on TestFlight before
using the review notes. No live campaign, distribution signing, physical guidance
or voice testing was performed in this phase.

Fetch the task branch and inspect its head and this file before continuing.
