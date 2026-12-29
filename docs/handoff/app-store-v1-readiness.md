# Wanderful App Store V1 readiness

- Branch `codex/app-store-v1-readiness` from `main` at `95be9a6`, rechecked 2026-12-29.
- Draft. Hold submission and production rollout.
- Goal is a testable V1 candidate and repeatable submission pack, including optional Apple sign-in per the December 22 decision.

## Completed and decisions

- Integrated `codex/route-weather-live-device`. The signed iPhone proof is historical. Added adaptive start controls and a large-text UI test.
- Bind each forecast to the current start and duration before the tile or packing list can reuse it. Enlarged the guest action. The example form moves consent and its button into the scrolling form at large text or when the keyboard leaves too little room. Return advances or finishes editing without giving permission.
- Applied the two-file multi-day fix and test from `0bd669b` after reproducing the issue on main. A profile's distance or time for one outing must not bound the whole trip. Explicit targets and loop defaults are unchanged.
- Required all six launch switches, linked User ID, Apple sign-in, WeatherKit and production App Attest in the release checks. The profile may authorize multiple environments. Keep tracked settings disabled pending public qualification.
- Discard unsolicited Apple email claims, and check the app identity and account service offline via `check-public-lane-config.js --submission`. No secret inspection or deployment.
- Updated both privacy pages, support, review notes, TestFlight, billing and screenshot plan. Verified both paywall locales with USD and EUR fixtures. Paywall toolchain uses the patched HTML parser. No campaign or price changes.
- Added German help at `/support#de` linked directly from the German profile. Aligned the German local StoreKit catalog and UI test prices with the December 17 snapshot (EUR 44.99 yearly, 6.99 weekly). Apple still supplies the live storefront prices.
- Documented SuperwallKit 4.16.1's vendor identifier header in both languages and flagged the purchase-purpose difference between its manifest and its documentation. Keep SDK events off. Confirm actual retention, linkage and analytics before publishing App Privacy.
- Fixed the dark-mode icon contrast on cream and yellow activity, consent and action controls. Only the icons on these light backgrounds use the artwork with dark strokes. The dark activity test passed and the before and after simulator images confirmed the change.
- The separate `codex/app-store-v1-routing` integration keeps the broader routing candidate out of this change.

## Checks

- Node 22 on main and candidate. Install, JS build, 10 route checks, generated configuration and offline public sample passed. Main had 2,601 passing, one failure (historical diff whitespace) and 19 skips. Candidate has 2,605 passing, zero failures and 19 skips. Removed only the three offending trailing spaces.
- The local PostgreSQL 17 account test and all 56 PostGIS 3.6.4 and App Attest tests passed on the candidate. Main also passed all 56 after rerunning two executor timeouts in a fresh cluster. No hosted database involved.
- Ran all 19 optional PostgreSQL test files against isolated synthetic data. Across main and both task branches, the same six files passed and the same 13 private operator test files reported 54 failed subtests (67 failures with the parent tests counted). Those include historic request counts and the single-use source transition guard. No real owner sessions, provider calls or changes to old budget controls.
- Both trees reproduced the landing site and passed its 14-page check. The verifier passed 82 main and 91 candidate fixture cases, plus stale-report recovery. Store drafts validated 33 fields. Superwall typecheck, four pricing tests and npm audit passed on the candidate.
- December 29 German guide and TestFlight checklist now cover the deployed service status, compact keyboard and multi-day test. Store export verified 40 files, including 33 text fields, a 35-row App Privacy worksheet, 25 blank route checks and 32 planned screenshots. The copy, screenshot and public URL suites passed (4 + 3 + 4). The image check flags linked folders and reminds the reviewer to check the large display slot if only medium images are supplied. Both trees passed the offline iPhone verifier suites (14 + 13).
- Main Debug and Release simulator builds passed. Main had 1,277 unit passes, three skips and three StoreKit failures on iOS 26.5. All 99 offline iPhone 17 Pro UI cases (after photo reruns and longer appearance timeouts) and both Release UI cases passed. The SE passed 3/4. The extra multi-day regression failed on a separate copy of main with 12.5 km or 240 minutes silently applied.
- `6047d4c` passed Debug and Release simulator builds. Of 1,287 unit tests, 1,280 passed, four skipped and the same three StoreKit tests failed with `SKInternalErrorDomain` code 3 on Xcode and iOS 26.5 ([Apple DTS](https://developer.apple.com/forums/thread/826971)). The skipped loopback test passed separately with two mock upstream calls. Live AI, routing and signed WeatherKit tests remain unrun here. The default configuration correctly failed the four incomplete production checks.
- On a disposable iPhone SE (3rd generation) the weather, guest, signed-out account and onboarding cases passed. The system-wide maximum text size exposed a hidden first field. After the fix, English loop, German loop and point-to-point through the local premium test screen all passed at that size. The synthetic price fixtures are not a purchase or storefront check.
- Both Release UI tests passed. The [isolated composition checks](../release/ARCHIVE_VERIFICATION.md) passed 47/47 with synthetic settings. The unsigned device archive compiled and was rejected on exactly the five signing and provisioning checks. No rehearsal was distributed.
- All 104 offline Debug UI cases passed on `6047d4c`. The run resumed after the first 81 passes. Two cases required one unchanged rerun. The recording showed a missed swipe on the result photo and a missed Saved tab tap on relaunch. Check both on hardware. On the SE, all five compact tests passed after the keyboard fix. Three additional cases passed at the maximum iOS text size, including a dark high-contrast review and localized checkout.
- The GPX regression test on an isolated copy of main produced a file rejected by the [GPX 1.1 schema](https://www.topografix.com/GPX/1/1/) at longitude +180°. Write the same meridian as −180° on export only. All 56 GPX tests passed with the correction. The schema accepted the synthetic file and gpxpy 1.6.2 read its four points, original name and elevations in order. Keep the final TestFlight export and independent import check open.
- `3da8466` built in both configurations, passed 1,281 unit cases with the same four skips and three StoreKit failures, the separate loopback and system GPX share. Two Release runs each missed a different first interaction. A two-iteration check after adding tab selection assertions exposed the same issue at Back after relaunch. Check hittability and selection with one deliberate press before testing the destination. Repeat both Release flows on the next build.
- December 29 read-only check. Backend production at `95be9a6` was READY and answered HTTP 200 on its Vercel host. The planned public API returned 404 at `/healthz`. The Vercel team was on Hobby. All four public pages matched main. Both privacy pages and support still differ from the candidate. No production changes.

## Remaining and next action

Finish the remaining simulator comparisons. See [the submission pack](../release/APP_STORE_SUBMISSION_V1.md) for live prerequisites. Public API qualification, account key and service, provider and billing approvals, device and TestFlight acceptance, signed archive, privacy report, final screenshots and App Store Connect submission remain open. No merge, external upload or release is authorized by this handoff.

## Continuation

Fetch both task branches, check for uncommitted changes and verify the current main before continuing. Keep private evidence and credentials outside Git.
