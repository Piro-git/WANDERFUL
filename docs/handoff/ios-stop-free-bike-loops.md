# Stop-free bicycle loops

- Branch `codex/ios-stop-free-bike-loops`
- Draft pending execution of the iOS simulator tests. Follow-up to [PR #44](https://github.com/Piro-git/WANDERFUL/pull/44)
- Base `0906832` on `main`

## Changes

- iOS advertises `stop_free_loop` for bicycle loops. It accepts the explicit empty stops and visits returned by GraphHopper round-trip repair while still validating the route geometry, anchors, and limits. The automatic-selection explanation reflects whether the route contains stops.
- The circular stop-order fallback now treats equal bearings as a zero-length gap. A regression fixture shows that the original code skipped a viable reorder and the fixed code tries it.
- Greptile re-reviewed the merged backend compatibility fix in PR #44 and marked it resolved at 5/5.

## Checks

- Backend build checked 583 files with zero failures.
- Backend suite passed 2,434 tests, with 18 skipped. All eight bicycle loop repair tests passed.
- The signed iOS Simulator build-for-testing and bundle signature verification passed on Xcode 26.5. XCTest did not produce results. The host launch stalled on the shared and isolated simulators. CoreSimulator reported an IPC error when the isolated run was interrupted.
- Live providers and physical devices were outside the fixture checks. Release the client against a backend with PR #44's capability contract.

## Continuation

Fetch the branch and check the follow-up PR before editing. Run DynamicResearchPlanningClientTests and SavedRouteStoreTests on a working iOS simulator. Check the live route measurements separately.
