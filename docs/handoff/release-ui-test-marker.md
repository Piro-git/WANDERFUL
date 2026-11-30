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
- 2026-11-30: the Release simulator build passed on this head with `origin/main` (`1a45d4e`) merged locally. The simulator artifact verifier passed all 45 checks with no failures, including `release_composition_markers`. A direct `strings` scan of the Release binary found neither `--trailmind-ui-testing` nor `--trailmind-staging-proof`. This is better than the earlier acceptance target of 41 passes and four signature failures. The simulator app is ad-hoc signed, so this result still makes no claim about device signing or App Store readiness.

## Next step

Ready for owner review. Use a distribution-signed archive for signing and App Store readiness checks once the paid developer account exists.
