# Wanderful App Store V1 readiness

- Branch `codex/app-store-v1-readiness` from `main` at `95be9a6`, 2026-12-24.
- Local work in progress. Hold submission and production rollout.
- Goal is a testable V1 candidate and repeatable submission pack, including optional Apple sign-in per the December 22 decision.

## Completed and decisions

- Integrated `codex/route-weather-live-device`. The signed iPhone proof is historical. Added adaptive start controls and a large-text UI test.
- Required all six launch switches, linked User ID, Apple sign-in, WeatherKit and production App Attest in the release checks. The profile may authorize multiple environments. Keep tracked settings disabled pending public qualification.
- Discard unsolicited Apple email claims, and check the app identity and account service offline via `check-public-lane-config.js --submission`. No secret inspection or deployment.
- Updated both privacy pages, support, review notes, TestFlight, billing and screenshot plan. Verified both paywall locales with USD and EUR fixtures. Paywall toolchain uses the patched HTML parser. No campaign or price changes.
- The separate `codex/app-store-v1-routing` integration keeps the broader routing candidate out of this change.

## Checks

- Node 22 on main and candidate. Install, JS build, 10 route checks, generated configuration and offline public sample passed. Main had 2,601 passing, one failure (historical diff whitespace) and 19 skips. Candidate has 2,605 passing, zero failures and 19 skips. Removed only the three offending trailing spaces.
- Candidate disposable PostgreSQL 17 account and App Attest suites passed (1 + 8). No hosted database involved.
- Both trees reproduced the landing site and passed its 14-page check. The verifier passed 82 main and 91 candidate fixture cases, plus stale-report recovery. Store drafts validated 33 fields. Superwall typecheck, four pricing tests and npm audit passed on the candidate.
- Main Debug and Release simulator builds passed. Main unit tests showed 1,277 passes, three skips and three StoreKit failures on iOS 26.5. Simulator UI comparisons and candidate builds are in progress.

## Remaining and next action

Finish simulator comparisons and isolated composition checks. See [the submission pack](../release/APP_STORE_SUBMISSION_V1.md) for live prerequisites. Public API qualification, account key and service, provider and billing approvals, device and TestFlight acceptance, signed archive, privacy report, final screenshots and App Store Connect submission remain open. No merge, external upload or release is authorized by this handoff.

## Continuation

Fetch both task branches, check for uncommitted changes and verify the current main before continuing. Keep private evidence and credentials outside Git.
