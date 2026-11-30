# Task handoff

- Task / branch: route weather (WeatherKit) on current main / `codex/route-weatherkit-v1`
- Status: in review; `ROUTE_WEATHER_ENABLED` stays `false`
- Last writer: local Mac, 2026-11-28
- Goal: bring the on-device WeatherKit weather from `claude/route-weather-ux`
  (and the launch scope docs from `claude/launch-v1-scope`) onto current main,
  so turning weather on after the paid developer account exists is a flag change.

## What the merge does

- Merges `origin/claude/route-weather-ux` (based 315 commits behind main) into
  main @ `1a45d4e`. 11 files conflicted; main's redesigned route detail wins:
  - Route detail keeps the "Weather" tile plus sheet. The sheet's card takes the
    trip start (`start: $tripStart`); the local reports keep their date picker,
    bound to the same start; the sunset tile uses that start; a forecast for
    another start is discarded.
  - Packing list: main's `HikePreparationView` and `PreparationRouteContext` stay;
    the context now reads WeatherKit hours (temperature, sustained wind, hourly
    precipitation, rain start by route distance). The branch's
    `RouteWeatherPackingSection`, `RouteWeatherPackingHint` and their strings and
    test are dropped as redundant.
  - `RouteWeatherCard`: the branch's WeatherKit card with main's styling
    (Wanderful fonts, `inkSecondary`, `wanderfulCard()`, 44 pt targets); a local
    `RouteTripStartChip` replaces Home's removed `PromptChip`.
  - `TrailMindBackendConfiguration.routeWeatherEnabled()` is the flag alone
    (`routeWeatherAvailable`); it used to require a backend.
  - About lists the weather data flow only while the flag is on
    (`dataFlowItems` vs `allDataFlowItems`).
  - `plannedStartAt` is saved with routes next to main's `wishCoverage` and
    `guideStory`.
  - Debug and Release entitlements request `com.apple.developer.weatherkit`. The
    personal iPhone lane signs with the empty `Configuration/PersonalTest.entitlements`
    and is unaffected; the release verifier has no entitlement allowlist.
- Docs: `AGENTS.md` launch scope note, `docs/release/LAUNCH_V1_SCOPE_2026-11.md`
  with the 2026-11-28 owner decisions, privacy inventory row.

## Checks

- Debug simulator `build-for-testing` (app and unit tests): succeeded, no
  warnings in the touched files.
- Unit suite (`-parallel-testing-enabled NO`; parallel clones filled the disk on
  the first run): 1165 tests, 1159 passed, 3 skipped, 3 failed. The three
  failures are the known StoreKit environment failures that also fail on main
  (`testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions`,
  `testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess`,
  `testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration`).
- Saving fix found in review: opening a saved route no longer re-saves it (that
  refreshed its saved date and order); only a changed start is saved. New test
  `testPlannedStartSurvivesSavingAndOlderRecordsHaveNone`.
- UI, 2026-11-30, after a Mac restart: all 52 `TrailMindCriticalPathUITests`
  passed on head `57c6605` (iPhone 17 Pro simulator, iOS 26.5, no parallel
  testing, about 29 minutes). The staging-proof UI tests were not run; they
  need a staging setup.
- Release simulator build: succeeded. `scripts/verify-release-artifact.sh
  simulator-app` reported 44 of 45 passed. The only failure is
  `release_composition_markers`: the UI-test marker that is also in Release on
  current main and that PR #66 removes. Built together with PR #66 (local merge,
  not pushed): 45 of 45 passed. The WeatherKit entitlement passed the
  entitlement check. The simulator app is ad-hoc signed, so this says nothing
  about device signing.
- No merge conflicts with PRs #65, #66, #67 or #69.
- Pre-merge reviews (Claude Opus, Claude Sonnet), 2026-11-30: weather-off gate,
  stored-record decoding and units confirmed. Fixed afterwards: a date change on a
  saved route now keeps local reports checked on the screen
  (`routeWithTripStart` uses `currentConditions`), updates the record in place
  through `SavedRoutesModel.updateSaved` (keeps its place in Saved, never re-adds a
  route removed meanwhile; new test
  `testUpdatingASavedRouteKeepsItsPlaceAndNeverReAddsARemovedRoute`), and the
  toolbar Save records the saved start. The unused string "Uses the start time
  from the weather card." is removed. SavedRouteStoreTests, RouteWeatherTests and
  ReleaseSurfaceTruthTests: 84/84 passed.
- Left for later (low): `RouteCardStopPhoto.swift` route link does not pass
  `plannedStartAt`; rain start in the packing list is coarse (start, halfway,
  finish only). Check both before switching weather on.
- Not run: live WeatherKit (needs the paid team's App ID capability).

## Open before switching weather on

- The WeatherKit entitlement is already in the Debug and Release entitlements.
  The first signed archive needs the WeatherKit capability on the App ID even
  while weather stays off; automatic signing can add it.

- The tile shows temperature and rain or wind without the Apple Weather mark;
  the mark and legal link are in the sheet. Check Apple's attribution rules.
- Signed-device acceptance: live forecast, light/dark mark, offline state,
  sunset note, packing list with a forecast.
- App Privacy: location sent to Apple for the forecast.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
