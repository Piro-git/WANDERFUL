# Task handoff

- Task / branch: Live WeatherKit signed-device proof, Release wiring & outdoor UX redesign / `codex/route-weather-live-device`
- Status: ready for review (branch checkpoint; not merged to `main`)
- Last writer: local; active
- Goal: Verify live Apple WeatherKit responses and attribution on a signed physical iPhone using `app.getwanderful.ios`, restore the Release WeatherKit entitlement and V1 verifier/contract checks, and redesign the route weather sheet and tile for outdoor decision-making.

## Completed and decisions

- **Signed-device live WeatherKit proof & Release wiring:**
  - Added opt-in signed-device test `RouteWeatherTests.testLiveWeatherKitForecastOnSignedDevice` (`TEST_RUNNER_WANDERFUL_LIVE_WEATHERKIT_TEST=1`, `#if !targetEnvironment(simulator)`) and verified real `WeatherService.shared` forecasts, Apple Weather light/dark marks, packing list handoff, offline error state and outside-horizon boundary on a physical iPhone 17 Pro signed as `app.getwanderful.ios`.
  - Restored `com.apple.developer.weatherkit = true` in `TrailMind/TrailMindRelease.entitlements`, updated `scripts/release-contract.json` (`ROUTE_WEATHER_ENABLED = "true"`), `scripts/verify-release-artifact.sh`, `scripts/test-release-artifact-verifier.sh`, `TrailMindTests/ReleaseSurfaceTruthTests.swift`, `TrailMindTests/AppEnvironmentTests.swift`, and `docs/release/LAUNCH_V1_SCOPE_2026-11.md`. Tracked `Configuration/Shared.xcconfig` stays fail-closed `false` until launch.
- **Outdoor UX redesign (`RouteWeather.swift`, `RouteWeatherClient.swift`, `RouteWeatherCard.swift`, `RouteBeforeYouGoTiles.swift`, `RouteWeather.xcstrings`):**
  - Model & client: added `apparentTemperatureC` ("Feels like") from `HourWeather.apparentTemperature`, added `RouteWeatherOutlook` metrics (`apparentMinC`/`apparentMaxC`, `maxWindKmh`, `maxGustKmh`, `maxPrecipitationChancePercent`, `maxPrecipitationMmPerHour`, `skyTone`, `filledSymbolName`), and parallelized the 3 sample points + attribution + daylight requests with `async let`.
  - Weather sheet UX: added `−1 h` / `+1 h` start-time quick-shift controls with estimated finish time; atmospheric Wanderful sticker Sky Hero card (WCAG ≥ 5:1 contrast gradient per `skyTone`, large weather symbol, temperature range, headline, feels-like and wind/UV pills, clean whole-hour duration pill); 2×2 outdoor metric tiles (Temperature + Feels like, Precipitation, Wind & Gusts, UV index with scale); graphical `DaylightTimelineBar` showing the planned trip window against sunrise/sunset; visual hourly route strip with Start/Halfway/Finish section pills, relative vertical temperature trend indicator, rain-probability fill bar, wind speed, and sky-tinted icon badges for crisp Light Mode clouds; vertical connected route-stages timeline (`Start · Halfway · Finish` with km markers); full EN/DE localization in `RouteWeather.xcstrings`.
  - Route detail tile UX: matched `RouteWeatherTile` symbol and sky gradient to the actual forecast outlook, prioritized actionable rain/gust details, and moved `RouteWeatherAttribution` to a clean row immediately below the weather tile row so `Weather` and `Packing list` keep identical heights side by side.
- **Real-world provisioning note (follow-up):** In Apple's real provisioning profile for `app.getwanderful.ios`, `com.apple.developer.weatherkit` is boolean `true`, while `com.apple.developer.devicecheck.appattest-environment` is an array (`["development", "production"]`), which causes `plutil -extract ... raw` in `validate_provisioning_profile` to return `2` instead of `"production"`. Fix before running `distribution-signed-archive` verification on a real archive.

## Checks

- Live signed physical device test (`xcodebuild test`, Debug, `app.getwanderful.ios`, `ROUTE_WEATHER_ENABLED=true`, `TEST_RUNNER_WANDERFUL_LIVE_WEATHERKIT_TEST=1`) after redesign: **passed** (`13.359 s`, 1/1; parallel live fetch `0.029 s`, `apparentTemperature` `2–3 °C`, 6 screenshots verified for Light/Dark/Rain+Wind+Dusk/Tile/Offline).
- Signed Release device build (`generic/platform=iOS`, `app.getwanderful.ios`, paid Apple Developer automatic provisioning): **passed** (verified `com.apple.developer.weatherkit = true` in entitlements and embedded profile).
- Release Simulator build (`iPhone 17 Pro Simulator`, iOS 26.5): **passed** after final Light Mode polish.
- Debug Simulator focused unit suites (`AppEnvironmentTests`, `PreparationRouteContextTests`, `PrivacyReleaseContentTests`, `ReleaseSurfaceTruthTests`, `RouteWeatherTests`, serial run without PersonalTest overrides): **passed** (89 executed across the 5 suites, 88 passed, 1 skipped live device test, 0 failures; final `RouteWeatherTests` rerun after polish: 15 executed, 14 passed, 1 skipped, 0 failures).
- `zsh scripts/test-release-artifact-verifier.sh`: **passed** (83 isolated command cases plus stale-report recovery).
- `python3 scripts/test-app-store-copy.py` and `python3 scripts/app-store-copy.py`: **passed** (2 tests, 33 draft fields).
- Not run: full 1,270-test `TrailMindTests` serial comparison on branch vs `origin/main` and UI tests (another worktree was running Simulator UI tests), backend tests (no `backend/` edits), landing site build (no `wanderful-landing-trail-buddy/` edits), Accessibility XXXL wrap for the `−1 h`/`+1 h`/`Finish` sub-row (observed slight truncation of `Finish` at Accessibility XXXL; minor follow-up if desired).

## Remaining and next action

- Before merging to `main`: run full serial `TrailMindTests` and affected UI tests on branch and `origin/main` once no other Simulator run is active.
- Optional minor Accessibility XXXL polish: stack the `Finish ~time` label below the `−1 h` / `+1 h` shift buttons when `dynamicTypeSize.isAccessibilitySize`.
- Before enabling `ROUTE_WEATHER_ENABLED=true` in the shipped launch build: publish both drafted weather paragraphs in `wanderful-landing-trail-buddy/datenschutz.html` and `privacy.html` and reconcile App Privacy in App Store Connect.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
