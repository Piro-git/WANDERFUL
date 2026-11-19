# Critical-path UI test baseline

- Branch `codex/ui-test-baseline`
- Status — restart in progress on the existing branch
- Base — freshly fetched `origin/main` at `a2abc76c276ddd524484873ba692830cfad17d08`

## Previous interrupted baseline

Ran Xcode 26.5 on the existing iPhone 17 Pro simulator with iOS 26.5. The clean checkout had neither optional private xcconfig. Free space was 5.3 GiB before starting and dropped to 2.1 GiB after the simulator booted. The run was stopped and its DerivedData removed. The partial log recorded these results from the 52-test suite.

| Test | Result |
| --- | --- |
| `testAppStoreVisualQAAtAccessibilityXXXLInDarkIncreasedContrastReducedMotion` | Failed in `tapHomeExample`. The Home loop example existed but never became hittable during the vertical swipe check. The test stopped before opening suggestions. |
| `testAppStoreVisualQAAtAccessibilityXXXLInLight` | Passed |
| `testAppStoreVisualQAAtStandardSizeInDark` | Started before shutdown and had no recorded verdict |

Baseline counts are 1 passed, 1 failed, 1 interrupted and 49 with no recorded start. The build reached XCTest and the cancelled run did not produce a complete result bundle.

```sh
test ! -e Configuration/PersonalTest.xcconfig &&
test ! -e Configuration/Local.xcconfig &&
df -k . | awk 'NR == 2 {print $4 " KiB available"; if ($4 < 3145728) exit 1}' &&
xcodebuild -project TrailMind.xcodeproj -scheme TrailMind \
  -destination "platform=iOS Simulator,id=${SIMULATOR_UDID}" \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -derivedDataPath "$PWD/.derived-ui-test-baseline" \
  -resultBundlePath "$PWD/.derived-ui-test-baseline/main.xcresult" \
  -only-testing:TrailMindUITests/TrailMindCriticalPathUITests \
  CODE_SIGNING_ALLOWED=NO test
```

## November 19 restart

The old worktree was clean and matched the pushed branch. It was removed, and the continuation checkout confirmed `origin/main` still at `a2abc76`. Both optional local xcconfigs were absent. Started with 15 GiB free and use a 6 GiB floor. The first build finished but XCTest could not connect to the simulator while it was coming up. The rerun first waited for `xcrun simctl bootstatus "$SIMULATOR_UDID" -b` and is executing the baseline on the original simulator with parallel testing disabled.

The baseline unit target logged 1,133 passes, nine assertion or thrown-error failures, one render-host crash and three existing opt-in skips. The four research expectation failures reflect the forwarded planning context and the measured-distance and access caveats. The render host needed the app theme. The background guidance test now waits for each fake location fix to be processed before comparing progress. These fixture changes passed Swift syntax parsing and await Simulator verification. The Keychain case needs ad hoc Simulator signing.

Three StoreKit runtime cases reproduced the catalog and local transaction errors recorded in [the prior investigation](../release/account-store-20260926/README.md#local-storekit-toolchain-blocker). Their assertions stay in place. The loopback HTTP contract can be enabled for reruns with the repository's offline server. The other two skips require live providers.

All four App Store visual baseline paths passed. The complete UI baseline and the post-fix runs are pending. GitHub Actions is blocked by the billing limit, so verification is local.
