# Critical-path UI test baseline

- Branch `codex/ui-test-baseline` and [draft PR #45](https://github.com/Piro-git/WANDERFUL/pull/45).
- GitHub `main` merged at `966120f6565ff60f8ba0ced97d1a089316ddf095`, including PR #40 (web research unavailable) and PR #41 (waterfall approach).
- Tested app and test source `5ac055882b7486dba60a0ff525063cbe7818bfa6`.
- iPhone 17 Pro (arm64), iOS Simulator 26.5 (23F77), Xcode 26.5 (17F42), Debug with ad hoc simulator signing.

## November 21 verification

| Suite | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| `TrailMindTests` | 1,150 | 3 | 2 |
| Critical path and route variants, run 1 | 56 | 0 | 0 |
| Critical path and route variants, run 2 | In progress | | |

Run 1 passed all 52 critical-path cases and all four route-variant cases, including the English and German web-outage notice. The signed test build succeeded. The full unit target reported 1,155 cases. The Swift and backend HTTP contract passed against the loopback fixture, which recorded exactly two mocked GraphHopper requests. The two existing live evaluations were unarmed. The built app had no backend URL or personal-test backend URL configured.

### StoreKit unit failures

| Case | Direct failure |
| --- | --- |
| `StoreKitCatalogTests.testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions` | `Product.products(for:)` returned an empty catalog. XCTest reported `StoreKit runtime gate failed: the bundled catalog was not exposed.` |
| `StoreKitTransactionLifecycleTests.testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration` | `SKTestSession.buyProduct` threw `notEntitled`. |
| `StoreKitTransactionLifecycleTests.testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess` | `SKTestSession.buyProduct` threw `notEntitled`. |

All three log `[SKTestSession] Error saving configuration file: Error Domain=SKInternalErrorDomain Code=3 "(null)"` and the same domain and code when clearing transactions. The checked-in fixture validation passed and `Wanderful.storekit` was present in the signed test bundle. Both lifecycle tests stop at Apple's transaction API before constructing `PremiumAccessStore`. Apple DTS identifies the same StoreKitTest configuration failure as FB22237318, and the same runtime build has been reported with matching diagnostics. Only iOS Simulator 26.5 was installed for this run. The StoreKit tests retain their assertions and remain enabled. [Apple Developer Forums](https://developer.apple.com/forums/thread/826971), [prior signed scheme reproduction](../release/account-store-20260926/README.md#local-storekit-toolchain-blocker).

## Repeat verification

1. Check `df -h /` before each build or test run and stop at the 6 GiB floor. Use one existing booted simulator, a single task-owned DerivedData directory, and ad hoc signing. Check that local xcconfigs are absent without opening them.
2. Build once with `xcodebuild -project TrailMind.xcodeproj -scheme TrailMind -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -derivedDataPath "$QA_DERIVED_DATA" -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= build-for-testing`.
3. Run `xcodebuild test-without-building -xctestrun "$QA_XCTESTRUN"` against that destination with parallel testing disabled and a unique result bundle for each run. Run `-only-testing:TrailMindUITests/TrailMindCriticalPathUITests -only-testing:TrailMindUITests/ResearchRouteVariantsUITests` twice in sequence. Run `-only-testing:TrailMindTests` with the loopback fixture `backend/scripts/offline-ios-route-contract.js` listening and `TEST_RUNNER_WANDERFUL_OFFLINE_CONTRACT_TEST=1`. Leave both live evaluations disabled.
4. Read the counts using `xcresulttool get test-results summary`, then remove the task-owned DerivedData.

## Prior baseline

The original complete run on `a2abc76` recorded 44 UI passes and 8 failures. The unit target recorded 1,133 passes, 9 ordinary failures, one render-host crash, and 3 opt-in skips. The branch repairs the composer language expectations, opens research evidence through Details & Sources, and scrolls route actions clear of fixed controls. The Premium UI cases use a simulator-only catalog and still exercise the real route gate and paywall controls. Unit fixes cover planning-context forwarding, measured route notices, location delivery timing, and theme injection. The previous signed unit rerun reduced failures to the same three StoreKit cases. All eight baseline UI failures passed in focused reruns, and the subsequent full attempt stopped before tests started when free space fell below the disk floor.
