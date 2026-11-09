# Normal launch recovery — 21 October 2026

Continue on `codex/iphone-acceptance-20261012`; do not switch the unfinished native acceptance work to main. The installed HTTP-test product was built from this branch at `637383a34f58cc14df3ea2c3f18cd256dcfe57c8`.

## Problem and change

A normally opened app with HTTP campaign metadata selected `OwnerNativeHTTPProbeView` even without the probe argument. Its run guard then returned immediately, leaving “Private acceptance is inactive.” on screen. The probe screen now requires the exact explicit `--wanderful-native-http-probe` argument. Normal root UI, onboarding and saved routes remain reachable independently of private activation metadata. Network authentication, expired-campaign rejection, existing identity and durable once claims are unchanged.

Two focused runtime regressions cover launch selection and normal UI access while expired HTTP configuration still rejects traffic without consuming its permit or claim. No provider, saved-route, theme or language preference behavior changed.

## Current verification

- Current iPhone build: PASS, signing disabled and all provider flags inactive.
- Current simulator app and selected unit/UI test targets: build-for-testing PASS.
- First targeted test execution stopped at the storage floor during simulator startup, before any test case. It is not a test PASS or assertion failure; original logs/results are retained privately. The owned simulator was shut down.
- Current device app legitimately signed and installed in place with all backend flags inactive: PASS. Same bundle, existing signing/Keychain entitlements and user data retained; no uninstall, reset or new enrollment. Strict signature, real entitlements and unchanged compiled sections were verified.
- The coordinator owns the next normal physical launch and direct UI inspection. No physical UI PASS is claimed yet.
- Simulator test execution remains incomplete because of storage; no additional boot or rebuild was attempted. The existing selected runtime and Home/composer tests can run later via test-without-building if adequate storage is available. The simulator-only product carries explicitly synthetic expired HTTP metadata for that regression; this is not an active backend grant or the installed device configuration.

The historical 37-test result remains separate. These source changes require their own current evidence. Physical normal startup and live route/photo/save/packing acceptance must not be inferred from a build or fixture check. The coordinator owns normal physical launch and any separately bounded provider run; previous campaigns and spend remain preserved.
