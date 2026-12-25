# Wanderful App Store V1 readiness

- Branch `codex/app-store-v1-readiness` from `main` at `95be9a6`, rechecked 2026-12-25.
- Draft. Hold submission and production rollout.
- Goal is a testable V1 candidate and repeatable submission pack, including optional Apple sign-in per the December 22 decision.

## Completed and decisions

- Integrated `codex/route-weather-live-device`. The signed iPhone proof is historical. Added adaptive start controls and a large-text UI test.
- Required all six launch switches, linked User ID, Apple sign-in, WeatherKit and production App Attest in the release checks. The profile may authorize multiple environments. Keep tracked settings disabled pending public qualification.
- Discard unsolicited Apple email claims, and check the app identity and account service offline via `check-public-lane-config.js --submission`. No secret inspection or deployment.
- Updated both privacy pages, support, review notes, TestFlight, billing and screenshot plan. Verified both paywall locales with USD and EUR fixtures. Paywall toolchain uses the patched HTML parser. No campaign or price changes.
- Documented SuperwallKit 4.16.1's vendor identifier header in both languages and flagged the purchase-purpose difference between its manifest and its documentation. Keep SDK events off. Confirm actual retention, linkage and analytics before publishing App Privacy.
- The separate `codex/app-store-v1-routing` integration keeps the broader routing candidate out of this change.

## Checks

- Node 22 on main and candidate. Install, JS build, 10 route checks, generated configuration and offline public sample passed. Main had 2,601 passing, one failure (historical diff whitespace) and 19 skips. Candidate has 2,605 passing, zero failures and 19 skips. Removed only the three offending trailing spaces.
- Candidate disposable PostgreSQL 17 account and App Attest suites passed (1 + 8). No hosted database involved.
- Both trees reproduced the landing site and passed its 14-page check. The verifier passed 82 main and 91 candidate fixture cases, plus stale-report recovery. Store drafts validated 33 fields. Superwall typecheck, four pricing tests and npm audit passed on the candidate.
- Store export verified 39 files, including 33 text fields, 25 blank route checks and 32 planned screenshots. The copy, screenshot and public URL suites passed (3 + 2 + 4). Both trees passed the offline iPhone verifier suites (14 + 13).
- Main Debug and Release simulator builds passed. Main unit tests showed 1,277 passes, three skips and three StoreKit failures on iOS 26.5. Main iPhone 17 Pro passed 15 selected flow tests after one photo fallback rerun, 2 Release cases, 13 review cases and 3 appearance sweeps with a longer time allowance. The SE passed 3 of 4. At maximum text size a swipe missed Help & safety after Privacy. Candidate comparisons are in progress.
- December 25 read-only check. Backend production at `95be9a6` was READY and answered HTTP 200 on its Vercel host. The planned public API returned 404 at `/healthz`. All four public pages matched main. Both privacy pages and support still differ from the candidate. No production changes.

## Remaining and next action

Finish simulator comparisons and isolated composition checks. See [the submission pack](../release/APP_STORE_SUBMISSION_V1.md) for live prerequisites. Public API qualification, account key and service, provider and billing approvals, device and TestFlight acceptance, signed archive, privacy report, final screenshots and App Store Connect submission remain open. No merge, external upload or release is authorized by this handoff.

## Continuation

Fetch both task branches, check for uncommitted changes and verify the current main before continuing. Keep private evidence and credentials outside Git.
