# iOS web research fallback

- Branch `codex/client-web-fallback`, based on fresh `origin/main` at `8ed316ba6ea1c4f30b99b9c5f895f6800d1f194a`.
- Ready for draft review.

## Changes

- The schema-3 client accepts an explicit `webResearchStatus: "unavailable"` when the web envelope is omitted. The GraphHopper path, measured stats, anchors, route provenance, sourced stops and quality review still go through their existing checks. A loop still needs a valid sourced stop. Older responses with a validated web envelope still decode.
- Suggestions and route detail reuse the planning notice style. The English and German copy come from the app’s string catalog. The typed status follows validated alternatives and saved routes so the notice remains available when reopening a route.
- The recovery screen presents the backend’s localized message for HTTP 422 `research_no_acceptable_route` and HTTP 503 `research_unavailable`. The current local copy covers missing or blank messages.

## Verification

- The tests-first build completed. The simulator shut down before XCTest could start. After rebooting the same simulator, `test-without-building` reproduced both regressions against the baseline app.
- The final focused Debug simulator build and test run passed on one iPhone 17 Pro with iOS 26.5. All 117 unit tests and the new UI test passed. The UI test opened the fixture route from suggestions and checked the notice in English light mode and German dark mode at the largest Dynamic Type size. The first implementation run exposed that the German notice began below the fold, so it moved above the request chips.
- Unit coverage includes legacy and explicit outage responses, loop and point-to-point routing, invalid provenance, invalid path metrics, missing or invalid mapped stops, saved-route compatibility, and stubbed backend errors.

From the repository root, use an available iPhone 17 Pro simulator and a fresh temporary DerivedData directory. Check `df -h /` before building and stop below 6 GB free.

```sh
dd=$(mktemp -d)
xcodebuild -project TrailMind.xcodeproj -scheme TrailMind \
  -configuration Debug -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath "$dd" CODE_SIGNING_ALLOWED=NO \
  -parallel-testing-enabled NO COMPILER_INDEX_STORE_ENABLE=NO \
  -only-testing:TrailMindTests/DynamicResearchPlanningClientTests \
  -only-testing:TrailMindTests/DurableResearchTransportTests \
  -only-testing:TrailMindTests/DynamicWebResearchTests \
  -only-testing:TrailMindTests/RoutingFoundationTests \
  -only-testing:TrailMindTests/SavedRouteStoreTests/testWebOutageStatusSurvivesSavingARoutedResult \
  -only-testing:TrailMindTests/SavedRouteStoreTests/testMissingOutcomeMetadataPreservesExistingNamesWithoutRewritingFile \
  -only-testing:TrailMindUITests/ResearchRouteVariantsUITests/testWebOutageShowsRoutedSuggestionsAndDetailInBothLanguages \
  test
```

Verification used fixtures and stubs with zero production backend requests. The full app and UI suites, signed-device behavior, and live provider integration remain unverified. This branch is independent of `codex/ui-test-baseline`.
