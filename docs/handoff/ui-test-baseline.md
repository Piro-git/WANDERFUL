# Critical-path UI test baseline

- Branch `codex/ui-test-baseline` and [draft PR #45](https://github.com/Piro-git/WANDERFUL/pull/45).
- GitHub `main` is merged through `674cbee0d93e51c0fb3c09e17bdca9c41a5dc831` (PR #35), including `f7c4ea373205e282de51c266f6aa631b24df1b1f` (PR #44). The branch was initially updated to `966120f6565ff60f8ba0ced97d1a089316ddf095`, including PR #40 (web research unavailable) and PR #41 (waterfall approach).
- The two UI runs and full unit run used the signed build from `5ac055882b7486dba60a0ff525063cbe7818bfa6`. The later merges brought in backend, documentation and ignore-rule changes. At merge `b325f83d571af25b031cf96ae0cb3830eac6e6ae`, the iOS app, both test targets, Xcode project and tracked configuration exactly match the tested source.
- iPhone 17 Pro (arm64), iOS Simulator 26.5 (23F77), Xcode 26.5 (17F42), Debug with ad hoc simulator signing.

## November 21 verification

| Suite | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| `TrailMindTests` | 1,150 | 3 | 2 |
| Critical path and route variants, run 1 | 56 | 0 | 0 |
| Critical path and route variants, run 2 | 56 | 0 | 0 |
| Focused StoreKit retry via the shared scheme | 1 | 3 | 0 |
| Loopback HTTP contract after merging PR #44 | 1 | 0 | 0 |
| Loopback HTTP contract after merging PR #35 | 1 | 0 | 0 |

Both consecutive UI runs passed all 52 critical-path cases and all four route-variant cases, including the English and German web-outage notice. The signed test build succeeded. The full unit target reported 1,155 cases. All three loopback contract runs recorded exactly two mocked GraphHopper requests each. The two unit skips were the unarmed live evaluations for remote intent and route quality. The built app had no backend URL or personal-test backend URL configured.

### StoreKit unit failures

| Case | Direct failure |
| --- | --- |
| `StoreKitCatalogTests.testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions` | `Product.products(for:)` returned an empty catalog. XCTest reported `StoreKit runtime gate failed: the bundled catalog was not exposed.` |
| `StoreKitTransactionLifecycleTests.testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration` | `SKTestSession.buyProduct` threw `notEntitled`. |
| `StoreKitTransactionLifecycleTests.testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess` | `SKTestSession.buyProduct` threw `notEntitled`. |

All three log `[SKTestSession] Error saving configuration file: Error Domain=SKInternalErrorDomain Code=3 "(null)"` and the same domain and code when clearing transactions. The checked-in fixture validation passed and `Wanderful.storekit` was present in the signed test bundle. Both lifecycle tests stop at Apple's transaction API before constructing `PremiumAccessStore`. Apple DTS identifies the same StoreKitTest configuration failure as FB22237318, and the same runtime build has been reported with matching diagnostics. A focused signed `xcodebuild test` run through the shared `TrailMind` scheme reproduced all three errors and passed the fixture validation. Only iOS Simulator 26.5 was installed for this run. The StoreKit tests retain their assertions and remain enabled. [Apple Developer Forums](https://developer.apple.com/forums/thread/826971), [prior signed scheme reproduction](../release/account-store-20260926/README.md#local-storekit-toolchain-blocker).

## Updated review on main `cf9f84b`

The merge with current main applied cleanly. The signed Xcode 26.5 simulator build for testing and the backend build passed. The Premium UI test taps Restore Purchases and checks the fixture's failure message before continuing to the legal controls and closing the paywall.

The full unit rerun recorded 1,153 passes, the three StoreKit failures above and two opt-in skips. The voice test now waits for the final transcript to complete before changing language, addressing a scheduling-dependent failure from the first run. The offline HTTP contract passed and recorded two mocked GraphHopper requests.

Six of the seven selected UI cases passed before the scroll adjustment. The Premium XXL case stalled at the Home route idea. The test helper now scrolls the Home list toward that button. Both Premium cases and the research Dynamic Type case passed in the three-test rerun.

## Review before merge (2026-11-28)

Merged current `main` (`17f24a3`, including PR #54) without conflicts. GitHub Actions
cannot run on this private repository right now (account billing), so all checks
ran locally: Xcode 26.5, iPhone 17 Pro, iOS Simulator 26.5 (the only installed runtime),
Debug, parallel testing off.

| Suite | `main` 17f24a3 | This branch |
| --- | --- | --- |
| `TrailMindTests` | 1,147 passed, 8 failed, 3 skipped | 1,152 passed, 3 failed, 3 skipped |
| Critical path and route variants (UI) | 47 passed, 9 failed | 56 passed, 0 failed |

- The branch fixes all five non-StoreKit unit failures on `main` and all nine UI failures.
- The three remaining unit failures are the StoreKit cases above. They fail the same
  way on `main` and log `SKTestSession … SKInternalErrorDomain Code=3`: a StoreKitTest
  runtime problem on iOS Simulator 26.5, not a code failure. They stay enabled
  with their assertions.
- Release is unchanged. The removed `PremiumAccessFactory.makeStoreKitTest()` was
  compiled only for `DEBUG && targetEnvironment(simulator)`, and its replacement
  `UITestPremiumStorefront` is in `UITestLaunchSupport.swift` under the same guard.
  The Release simulator binary contains no UI-test launch symbols. Its built-artifact verifier result
  (40 passed, 5 failed: 4 unsigned-build signature checks plus the pre-existing
  `--trailmind-ui-testing` marker in production views) matches `main` exactly.
  The Superwall route gate and the native StoreKit paywall code are not touched.
- The Premium UI cases now use a local simulator catalog instead of the StoreKit
  configuration. StoreKit itself stays covered by the StoreKit integration tests.

## Remaining

Rerun the unchanged StoreKit cases with iOS Simulator 26.6 or newer and a compatible Xcode. Apple lists a simulator test-environment connection fix in the [iOS 26.6 release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-26_6-release-notes?language=objc). Separately, the Release binary still contains the `--trailmind-ui-testing` string from production views (`SuperwallOnboardingClient`, `RouteCardStopPhoto`, `RouteDetailView`), so the verifier's `release_composition_markers` check fails on `main` as well.

## Repeat verification

1. Check `df -h /` before each build or test run and stop at the 6 GiB floor. Use one existing booted simulator, a single task-owned DerivedData directory, and ad hoc signing. Check that local xcconfigs are absent without opening them.
2. Build once with `xcodebuild -project TrailMind.xcodeproj -scheme TrailMind -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -derivedDataPath "$QA_DERIVED_DATA" -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= build-for-testing`.
3. Run `xcodebuild test-without-building -xctestrun "$QA_XCTESTRUN"` against that destination with parallel testing disabled and a unique result bundle for each run. Run `-only-testing:TrailMindUITests/TrailMindCriticalPathUITests -only-testing:TrailMindUITests/ResearchRouteVariantsUITests` twice in sequence. Run `-only-testing:TrailMindTests` with the loopback fixture `backend/scripts/offline-ios-route-contract.js` listening and `TEST_RUNNER_WANDERFUL_OFFLINE_CONTRACT_TEST=1`. Leave both live evaluations disabled.
4. Read the counts using `xcresulttool get test-results summary`, then remove the task-owned DerivedData.

## Prior baseline

The original complete run on `a2abc76` recorded 44 UI passes and 8 failures. The unit target recorded 1,133 passes, 9 ordinary failures, one render-host crash, and 3 opt-in skips. The branch repairs the composer language expectations, opens research evidence through Details & Sources, and scrolls route actions clear of fixed controls. The Premium UI cases use a simulator-only catalog and still exercise the real route gate and paywall controls. Unit fixes cover planning-context forwarding, measured route notices, location delivery timing, and theme injection. The previous signed unit rerun reduced failures to the same three StoreKit cases. All eight baseline UI failures passed in focused reruns, and the subsequent full attempt stopped before tests started when free space fell below the disk floor.
