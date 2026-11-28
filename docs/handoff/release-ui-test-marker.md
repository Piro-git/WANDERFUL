# Release UI-test marker

- Branch `codex/release-ui-test-marker`
- Goal is to keep the UI-test launch marker out of the Release app.
- Baseline is `origin/main` at `d323b6e`. Its source tree matches the tested PR #45 head.

## Changes

The launch marker is defined once in Debug-only code. The UI-test composition, Superwall automation check, and stop-photo fixture use that constant. Route Detail skips reverse geocoding for UI tests in Debug. Release always uses the normal route time-zone lookup.

## Verification

- Debug simulator test build passed. The 52 critical-path UI tests and four route-variant UI tests all passed, matching the recorded `main` result.
- Release artifact verifier self-tests passed all 63 isolated command cases and the stale-report recovery case.
- The full unit run and unsigned Release simulator artifact verification are pending.

## Next step

Owner review. Use a distribution-signed archive for signing and App Store readiness checks.
