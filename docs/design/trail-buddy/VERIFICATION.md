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
