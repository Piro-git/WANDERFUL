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

## Detail checkpoint — final results

- Build and 28 preparation/release units passed; all 55 GPX exporter/lifecycle units passed.
- Source-sheet flow passed in both languages. The old-detail source-action failure is resolved. Measured-copy UI and the largest route-comparison layout passed.
- Narrative step labels and full accessibility XXXL text passed. The test language is now explicit so an earlier German run cannot relocalize its English section title.
- End-to-end light and dark flow passed, including map presentation, hidden detail tab bar, packing-list access, changing a packed state and restoring it. The final visual run was repeated after removing the overlap that covered map attribution. GPX system handoff passed.
- The backend narrative strings, order, providers and spoken prefixes are unchanged. “Stop photos” and “Route points” distinguish the adjacent photo/waypoint content from “Along the way”. Weather remains behind the existing validated flag; finite elevation and actual decoded stop images gate optional cards.
- QA snapshots are committed under `screenshots/`: normal light/dark home, results, detail and packing, a synthetic photo detail, and the largest story layout. VoiceOver structure/labels were checked through runtime accessibility trees and UI tests; spoken VoiceOver and physical-device guidance were not tested.

## Guidance checkpoint — final results

- 41 focused native tests passed: guidance geometry/model/temporal/location stream behavior, plus presentation tests for unknown signs and bearings including the date line. Routing and location-service behavior remain unchanged.
- All 7 existing guidance UI flows passed. A new light/dark visual test passed, including keeping guidance after End confirmation. After relocating/bounding the scoped native compass, the large-type dark/increased-contrast/reduced-motion test, pause/resume/end flow and light/dark visual test passed again.
- Screenshot review caught the compass near the status area and corrected its placement. A direct one-shot cancellation tap was transiently missed in a dark visual run; the final test uses the suite’s existing bounded tap-until-navigation helper and passed. No unresolved final focused UI failure remains.
- Turn banner is shown only with fresh on-route guidance; existing off-route/stale/permission/completion states remain. Progress and remaining estimates come from the existing model. The map follows the route-segment bearing, not an invented device heading. No arrival time, remaining ascent, POI facts or guide-chat UI is fabricated.
- `guidance-light.png` / `guidance-dark.png` are final simulator captures of explicit synthetic route/GPS fixtures. VoiceOver labels, grouping, controls and text-size layout were checked through UI tests/runtime trees; spoken VoiceOver, real GPS, live routing and physical-device behavior remain untested.

The full suite is **not** claimed green: the earlier full baseline/branch counts remain the comparison record. Later focused suites above passed. No manual deployment or database operation was performed by this task. GitHub also reports the existing repository-managed Vercel preview check; no deploy tool was invoked.

## Review handoff

[Draft PR #9](https://github.com/Piro-git/WANDERFUL/pull/9) targets main from `claude/trailbuddy-redesign`. Main through `0b5614f` is merged; the final main update contains only an existing handoff note and changes no tested app/test source. Source and QA checkpoints were pushed normally, with no rebase or force-push. Review and physical/live acceptance remain separate from these fixture checks.
