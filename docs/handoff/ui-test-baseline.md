# Critical-path UI test baseline

- Branch `codex/ui-test-baseline`
- Status — interrupted by the disk-space cutoff during the baseline run
- Base — freshly fetched `origin/main` at `a2abc76c276ddd524484873ba692830cfad17d08`

## Baseline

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

## Resume

Allow enough disk space for the build, simulator boot and result bundle while keeping at least 3 GiB free. Rerun the full baseline before applying fixes. Investigate the Home example scroll order first. The helper currently checks for hittability before it attempts to center the horizontally scrolling example. Source inspection confirms that the merged research fixture already supplies a simulated remote-AI reading. Research outcomes, the redesigned detail and Premium flows still need runtime verification.

This checkpoint contains the partial baseline only. The unit target and both post-fix full runs are pending. After fixing measured failures, add `-only-testing:TrailMindTests` to the full verification runs and use a distinct result bundle for each.
