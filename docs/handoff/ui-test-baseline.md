# Critical-path UI test baseline

- Branch `codex/ui-test-baseline`
- Verification base `9ecd4b9` from GitHub main. The new main commits since the baseline touched backend and docs only.
- Status — all eight baseline UI failures passed in focused reruns. Full verification remains blocked by disk space and the StoreKit runtime.
- Xcode 26.5, iOS 26.5, one existing iPhone 17 Pro simulator. GitHub Actions is blocked by the billing limit, so all results here are local.

## Before fixes

The first attempt at `a2abc76` stopped for low disk with one UI pass, one UI failure and one interrupted test. On restart the initial simulator launch also failed while the device was coming up. Waiting for `simctl bootstatus` before building resolved that launch failure.

The complete baseline on `a2abc76` ran 52 critical-path UI tests and 1,146 tests in the unit target. Its UI result was 44 passed and 8 failed. The unit target had 1,133 passes, 9 ordinary failures, one render-host crash and 3 opt-in skips.

| Baseline failures | Root cause and change |
| --- | --- |
| Composer language (1 UI) | The new greeting and online-consent submit labels replaced the strings the test expected. The assertion now checks the rendered greeting, input label and consent action in both languages. |
| Research detail (5 UI) | The simulated remote-AI reading already satisfies the planner. The tests reached route detail and looked for research evidence on its main screen. They now open Details & Sources and check the evidence, fit, limitations, safety text and fallback there as applicable. The large-text test uses the fixture's actual XXXL override. |
| Premium (2 UI) | The verified route opened. The invitation was absent because the local StoreKit catalog returned no products. A simulator UI fixture now supplies a catalog through the production Premium store so the tests exercise the app's verified-route gate and paywall. The real StoreKit integration tests retain their existing assertions. |
| Research planning (4 unit) | The coordinator forwards a planning context, and results carry measured distance and access caveats. Tests now check both contracts. |
| Guidance and native rendering (2 unit) | Guidance evaluated progress before its asynchronous fake fixes were processed. The separate local-conditions hosting test lacked the required theme. |
| Keychain (1 unit) | The unsigned baseline host lacked the Keychain entitlement. Verification uses ad hoc simulator signing. |
| StoreKit (3 integration tests in the unit target) | The local catalog was empty and StoreKitTest transactions failed with `notEntitled`. The [prior signed run](../release/account-store-20260926/README.md#local-storekit-toolchain-blocker) and [Apple's StoreKitTest issue](https://developer.apple.com/forums/thread/826971) record the same symptoms. |

All four App Store visual paths passed the complete baseline. Home Ideas is a vertical list, so the obsolete horizontal test gesture was removed. The research clarification scenario also passed the baseline.

## Verification

All eight baseline UI failures passed in focused reruns. On standard-size route detail, XCTest reported a row behind the fixed Start Route button as hittable and sent the tap to guidance. The test now scrolls the whole row above the fixed actions. The Premium checks scroll to both named products and both legal controls, whose accessibility role is Button on iOS 26.5.

The signed unit rerun produced 1,141 passed, 3 failed and 2 existing live-evaluation skips. The loopback HTTP contract passed with two mocked requests. The three StoreKit runtime integration cases are the remaining failures.

The first complete post-fix attempt started with 8.1 GiB free and stopped during the build when free space dropped to 5.86 GiB. XCTest recorded zero test starts. The second complete attempt was unrun. The test build directory and testing device set were cleaned, and the iPhone 17 Pro simulator was shut down. The draft PR is pending the green verification gate.

For the next verification, check disk before every build and stop at the 6 GiB floor. Both ignored local xcconfigs must be absent. Never open them. Use the offline HTTP fixture to exercise the opt-in contract and leave the two live provider evaluations unarmed.

```sh
test ! -e Configuration/Local.xcconfig &&
test ! -e Configuration/PersonalTest.xcconfig &&
df -h /System/Volumes/Data &&
xcrun simctl bootstatus "$SIMULATOR_UDID" -b
```

Run `npm ci --ignore-scripts --no-audit --no-fund` in `backend`, then start `node backend/scripts/offline-ios-route-contract.js` from the repo root in a separate terminal. Wait for the loopback fixture to listen before running XCTest.

```sh
TEST_RUNNER_WANDERFUL_OFFLINE_CONTRACT_TEST=1 \
xcodebuild -project TrailMind.xcodeproj -scheme TrailMind \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -derivedDataPath "$PWD/.derived-ui-test-baseline" \
  -resultBundlePath "$PWD/.derived-ui-test-baseline/$QA_RUN.xcresult" \
  -only-testing:TrailMindTests \
  -only-testing:TrailMindUITests/TrailMindCriticalPathUITests \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= test
```

Read the `.xcresult` counts before removing the task DerivedData. Run `xcrun simctl --set testing delete all` after each full run and shut down the simulator at the end. The loopback fixture should report two mocked requests.
