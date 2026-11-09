# Trail Buddy verification

## main baseline — 2026-11-09

`origin/main` at `b8e3f8f`, clean detached checkout. Xcode / iPhone 17 Pro simulator, iOS 26.5. No credentials copied into the checkout.

Unit tests: 1023 passed, 10 failed, 3 skipped (1036 total).

Existing failures:

- `BackendRouteClientTests/testBackendGatewayCancellationStopsTransportAndRejectsLateResponse()`
- `StoreKitCatalogTests/testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions()`
- `OutdoorAdventurePlanningCoordinatorTests/testCoordinatorInvokesClientExactlyOnce()`
- `PlannerViewModelResearchGuidedPlanningTests/testPartialDisplaysVerifiedAlternativesWithBoundedNoticeAndAllContext()`
- `PlannerViewModelResearchGuidedPlanningTests/testReadyInvokesCoordinatorOnceWithoutLegacyRoutingAndForwardsOnlyAdaptedIntent()`
- `OutdoorAdventurePlanningClientTests/testResearchLedCallerConsumesBackendGeneratedSyntheticFixture()`
- `ReleaseSurfaceTruthTests/testRouteSuggestionsExposeOneCompleteOuterAccessibilityAction()`
- `OutdoorAdventurePlanningCoordinatorTests/testUnsupportedPreservesNormalizedIntentRatherThanRequestIntent()`
- `StoreKitTransactionLifecycleTests/testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess()`
- `StoreKitTransactionLifecycleTests/testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration()`

The MCP test call timed out after 300 seconds; its existing Xcode process completed. Counts above come from the finished `.xcresult`, not the timed-out tool response.

Simulator builds and fixture checks do not prove live routing, physical-device acceptance, App Store readiness, StoreKit entitlement setup or VoiceOver audio behavior.

## Merge checkpoint

Simulator build-for-testing succeeded. Branch units: 1024 passed, 9 failed, 3 skipped. All failures are in the baseline set; the baseline-only cancellation timing failure passed on the branch. This establishes no new failing unit-test case, not a fully green suite.

Added a focused UI test for the route-shape selection surviving tab switches; execution follows with the screen checks.

## Results checkpoint

- 69 focused unit tests passed (photo eligibility/resolver/nearby search, map thumbnails, route accessibility and release surfaces). The pre-existing accessibility source assertion now targets the actual card component instead of its former file.
- Core UI: composer, route-shape selection across tabs, three loop options and point-to-point production actions passed.
- Final results UI: all five photo-failure modes, largest German text, photo-to-map swipe and localized route copy/statistics passed. The source-flow test passed for English, then failed opening the source sheet in the **old German detail** (not the result card). This remains a step-3 check; the suite is not reported as fully green.
- Screenshot QA found and corrected a loaded-gallery page mismatch and oversized overlay labels. The media header now uses the native page-style TabView, resets when gallery identities change and has a bounded hit region. Accessibility text moves below media; comparison labels move above it at large sizes.
- Dark appearance and full detail/packing verification follow in step 3. Spoken VoiceOver and live provider calls have not been tested.

Screenshots in `screenshots/` are real simulator captures with explicit offline test fixtures. The cyan/yellow image says SYNTHETIC UI FIXTURE; it is not a place photograph. The route geometry/stats shown there are test data, not proof of a real supported route.

## PR #7 merge baseline

Merged `a07abda` before detail edits. All 83 dynamic-research / saved-route native tests and all 7 backend story tests passed. No narrative or backend behavior changed.
