# Wanderful App Store V1 readiness

- Branch `codex/app-store-v1-readiness` from `main` at `95be9a6`, rechecked 2026-12-26.
- Draft. Hold submission and production rollout.
- Goal is a testable V1 candidate and repeatable submission pack, including optional Apple sign-in per the December 22 decision.

## Completed and decisions

- Integrated `codex/route-weather-live-device`. The signed iPhone proof is historical. Added adaptive start controls and a large-text UI test.
- Bind each forecast to the current start and duration before the tile or packing list can reuse it. Enlarged the guest action and made the example locations, disclosure and confirmation scroll together at accessibility sizes.
- Required all six launch switches, linked User ID, Apple sign-in, WeatherKit and production App Attest in the release checks. The profile may authorize multiple environments. Keep tracked settings disabled pending public qualification.
- Discard unsolicited Apple email claims, and check the app identity and account service offline via `check-public-lane-config.js --submission`. No secret inspection or deployment.
- Updated both privacy pages, support, review notes, TestFlight, billing and screenshot plan. Verified both paywall locales with USD and EUR fixtures. Paywall toolchain uses the patched HTML parser. No campaign or price changes.
- Documented SuperwallKit 4.16.1's vendor identifier header in both languages and flagged the purchase-purpose difference between its manifest and its documentation. Keep SDK events off. Confirm actual retention, linkage and analytics before publishing App Privacy.
- The separate `codex/app-store-v1-routing` integration keeps the broader routing candidate out of this change.

## Checks

- Node 22 on main and candidate. Install, JS build, 10 route checks, generated configuration and offline public sample passed. Main had 2,601 passing, one failure (historical diff whitespace) and 19 skips. Candidate has 2,605 passing, zero failures and 19 skips. Removed only the three offending trailing spaces.
- The local PostgreSQL 17 account test and all 56 PostGIS 3.6.4 and App Attest tests passed on the candidate. Main also passed all 56 after rerunning two executor timeouts in a fresh cluster. No hosted database involved.
- Both trees reproduced the landing site and passed its 14-page check. The verifier passed 82 main and 91 candidate fixture cases, plus stale-report recovery. Store drafts validated 33 fields. Superwall typecheck, four pricing tests and npm audit passed on the candidate.
- Store export verified 40 files, including 33 text fields, a 35-row App Privacy worksheet, 25 blank route checks and 32 planned screenshots. The copy, screenshot and public URL suites passed (4 + 2 + 4). Both trees passed the offline iPhone verifier suites (14 + 13).
- Main Debug and Release simulator builds passed. Main unit tests showed 1,277 passes, three skips and three StoreKit failures on iOS 26.5. Main iPhone 17 Pro passed 15 selected flow tests after one photo fallback rerun, 2 Release cases, 13 review cases and 3 appearance sweeps with a longer time allowance. The SE passed 3 of 4. At maximum text size a swipe missed Help & safety after Privacy.
- Candidate `a322bde` passed Debug and Release simulator builds. Of 1,285 unit tests, 1,278 passed, four skipped and the same three StoreKit tests failed with `SKInternalErrorDomain` code 3 on Xcode and iOS 26.5 ([Apple DTS](https://developer.apple.com/forums/thread/826971)). The skipped loopback test passed separately with two mock upstream calls. Live AI, routing and signed WeatherKit tests remain unrun here. The default configuration correctly failed the four incomplete production checks.
- On a disposable iPhone SE (3rd generation) the weather, guest, signed-out account and onboarding cases passed. The system-wide maximum text size exposed a hidden first field. After the fix, English loop, German loop and point-to-point through the local premium test screen all passed at that size. The synthetic price fixtures are not a purchase or storefront check.
- December 26 read-only check. Backend production at `95be9a6` was READY and answered HTTP 200 on its Vercel host. The planned public API returned 404 at `/healthz`. All four public pages matched main. Both privacy pages and support still differ from the candidate. No production changes.

## Remaining and next action

Finish simulator comparisons and isolated composition checks. See [the submission pack](../release/APP_STORE_SUBMISSION_V1.md) for live prerequisites. Public API qualification, account key and service, provider and billing approvals, device and TestFlight acceptance, signed archive, privacy report, final screenshots and App Store Connect submission remain open. No merge, external upload or release is authorized by this handoff.

## Continuation

Fetch both task branches, check for uncommitted changes and verify the current main before continuing. Keep private evidence and credentials outside Git.
