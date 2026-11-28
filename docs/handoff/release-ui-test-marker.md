# Release UI-test marker

- Branch `codex/release-ui-test-marker`
- Goal is to keep the UI-test launch marker out of the Release app.
- Baseline is `origin/main` at `d323b6e`. Its source tree matches the tested PR #45 head.

## Changes

The launch marker is defined once in Debug-only code. The UI-test composition, Superwall automation check, and stop-photo fixture use that constant. Route Detail skips reverse geocoding for UI tests in Debug. Release always uses the normal route time-zone lookup.

## Verification

- Debug simulator test build passed. The 52 critical-path UI tests and four route-variant UI tests all passed, matching the recorded `main` result.
- Release artifact verifier self-tests passed all 63 isolated command cases and the stale-report recovery case.
- The full unit target recorded 1,153 passes, three failures, and two opt-in skips. The three failures match the previously recorded iOS Simulator 26.5 StoreKit catalog and transaction lifecycle failures. The loopback fixture passed with two mocked GraphHopper calls.
- Release simulator build and unsigned artifact verification are pending. The Mac is below the requested 8 GiB free build minimum. The baseline verifier result is 40 passes and five failures. The acceptance target is 41 passes with only the four expected signature-related failures.

## Next step

Build Release once space is available, run the simulator artifact verifier, then mark the PR ready for owner review. Use a distribution-signed archive for signing and App Store readiness checks.
