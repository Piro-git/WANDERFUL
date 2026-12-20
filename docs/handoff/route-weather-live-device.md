# Task handoff

- Task / branch: Live WeatherKit signed-device proof & Release wiring / `codex/route-weather-live-device`
- Status: ready for review (branch checkpoint; not merged to `main`)
- Last writer: local; active
- Goal: Verify live Apple WeatherKit responses and attribution on a signed physical iPhone using the registered `app.getwanderful.ios` App ID, then restore the Release WeatherKit entitlement and update the V1 release contract, verifier, tests and launch scope docs.

## Completed and decisions

- Verified live Apple WeatherKit on a signed physical iPhone 17 Pro (`app.getwanderful.ios` with paid Apple Developer provisioning and `com.apple.developer.weatherkit`):
  - Added an opt-in physical-device test `RouteWeatherTests.testLiveWeatherKitForecastOnSignedDevice` in `TrailMindTests/RouteWeatherTests.swift` (gated by `TEST_RUNNER_WANDERFUL_LIVE_WEATHERKIT_TEST=1` and `#if !targetEnvironment(simulator)` so CI and simulator runs stay offline and deterministic).
  - Observed live `RouteWeatherClient().forecast(...)` return `.available` in `1.57 s` (`pointsCount=3`, `hoursCount=4`, finite values, `daylightPresent=true`, fresh metadata), verified both Apple Weather light and dark mark assets download and decode, visually inspected live Light and Dark Mode renderings of `RouteWeatherCard` and `RouteBeforeYouGoSection` (tile + attribution pill), verified `PreparationRouteContext` packing-list handoff, and verified offline/error and outside-horizon handling.
- Restored `com.apple.developer.weatherkit = true` in `TrailMind/TrailMindRelease.entitlements`.
- Updated V1 launch contract and verifier together:
  - `scripts/release-contract.json`: set `ROUTE_WEATHER_ENABLED` to `"true"` (matching the other V1 launch flags; tracked `Configuration/Shared.xcconfig` stays fail-closed `false` until launch configuration is enabled alongside the privacy policy paragraphs).
  - `scripts/verify-release-artifact.sh` and `scripts/test-release-artifact-verifier.sh`: accept `ROUTE_WEATHER_ENABLED="true"` in the contract and require `com.apple.developer.weatherkit == true` in `distribution-signed-archive` entitlements and embedded provisioning profiles.
  - Updated `TrailMindTests/ReleaseSurfaceTruthTests.swift` and `TrailMindTests/AppEnvironmentTests.swift` to reflect the restored Release entitlement and updated launch contract.
  - Recorded the signed-device acceptance and remaining launch-time steps in `docs/release/LAUNCH_V1_SCOPE_2026-11.md`.
- Real-world provisioning finding for a follow-up before distribution archive verification: inspecting the real Apple provisioning profile for `app.getwanderful.ios` showed `com.apple.developer.weatherkit` as boolean `true`, while `com.apple.developer.devicecheck.appattest-environment` is an array (`["development", "production"]`), which causes `plutil -extract ... raw` in `validate_provisioning_profile` to return `2` instead of `"production"`. Left out of scope for this WeatherKit change; fix before running `distribution-signed-archive` verification on a real archive.

## Checks

- Live signed physical device test (`xcodebuild test`, Debug, `app.getwanderful.ios`, `ROUTE_WEATHER_ENABLED=true`, `TEST_RUNNER_WANDERFUL_LIVE_WEATHERKIT_TEST=1`): **passed** (`12.666 s`, 1/1).
- Signed Release device build (`xcodebuild build`, Release, `generic/platform=iOS`, paid Apple Developer automatic provisioning): **passed**; signed entitlements contain `com.apple.developer.weatherkit = true` and `com.apple.developer.devicecheck.appattest-environment = production`; embedded profile has `com.apple.developer.weatherkit = true`.
- `zsh scripts/test-release-artifact-verifier.sh`: **passed** (83 isolated command cases plus stale-report recovery).
- `python3 scripts/test-app-store-copy.py` and `python3 scripts/app-store-copy.py`: **passed** (2 tests, 33 draft fields).
- Release Simulator build (`iPhone 17 Pro Simulator`, iOS 26.5) + `scripts/verify-release-artifact.sh simulator-app`: **build passed**, verifier passed 43/47 checks including `entitlement_contract` (only the 4 expected pre-launch gates failed: `feature_flag_contract`, `service_configuration_contract`, `monetization_configuration_contract`, `production_backend_identity`).
- Debug Simulator build + focused unit suites (`AppEnvironmentTests`, `PreparationRouteContextTests`, `PrivacyReleaseContentTests`, `ReleaseSurfaceTruthTests`, `RouteWeatherTests`, serial run without PersonalTest overrides): **passed** (89 executed, 88 passed, 1 skipped live device test, 0 failures).
- Not run: full 1,270-test `TrailMindTests` serial run on both branch and `origin/main`, UI tests (another worktree was running an Xcode Simulator build), backend test suite (no `backend/` changes), and landing site build (no `wanderful-landing-trail-buddy/` changes).

## Remaining and next action

- Before merging to `main`: run the full serial `TrailMindTests` and affected UI tests on the branch and `origin/main` once no other Xcode build is running.
- Before flipping `ROUTE_WEATHER_ENABLED=true` in the shipped launch build: publish the already-drafted weather paragraphs in `wanderful-landing-trail-buddy/datenschutz.html` and `privacy.html` and reconcile App Privacy in App Store Connect.
- Follow-up before real distribution archive verification: update `validate_provisioning_profile` in `scripts/verify-release-artifact.sh` to accept an array containing `production` for `com.apple.developer.devicecheck.appattest-environment`.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
