# Task handoff

- Task / branch: route detail redesign · `codex/route-detail-redesign` (from `origin/main` at PR #16 merge)
- Status: ready for review (draft PR)
- Last writer: local Mac; active
- Goal: turn the overloaded route detail into the "second most important screen": user-first, Apple-simple, in the home screen's illustrated Wanderful style, while keeping every safety, source and trust detail one tap away.

## Completed and decisions

Approved by the owner in chat via two HTML mockups (layout v2 in valley green; colourful "Before you go" tiles).

- **Hero:** the existing photo pager stays (swipe photos, Apple map as last page). A drawn ridge with firs overlaps its bottom edge; credit, page control and the source button sit above it. The map gets a bottom safe-area padding so MapKit's legal notice stays visible. At accessibility sizes the ridge sits below the pager because the credit moves under the image there.
- **Valley content** (white on `valleyTop → valleyBottom`, short blend so small text stays ≥ 4.5:1): title + pills, notices (verification, research variant, blocking restriction banner), glass stat tiles (home "Deine Woche" style), elevation profile drawn as a small hill (real profile; sun/firs/flag/mascot are decoration only), Trail Buddy bubble, wish badges, "Unterwegs" trail, day-by-day, "Before you go" tiles, stays, "Details & sources", footer.
- **Trail Buddy text:** guide story opening when present, otherwise a sentence built only from measured landmarks (summit and steepest ~1 km climb from the routed path with elevations). No landmark → no bubble.
- **Wish badges:** filled sticker + yellow check only for measured fits/met wishes; dashed for requested-only/unconfirmed.
- **Trail:** schematic sand path through stops in backend visit order (not a map). Polaroids alternate sides, show the stop photo (Commons credit on the card) or a category placeholder, a km chip only when the stop is ≤ 300 m from the path. Sourced stops keep `route.stop.open.N` and open the map focused on them. Linear, untilted list at accessibility sizes; path draw-in animation is skipped with Reduce Motion.
- **Tiles:** weather (Apple-Weather blue, tone changes with rain/wind; opens existing `RouteWeatherCard` in a sheet; still behind `routeWeatherAvailable`), packing list (`backpack.fill`, sage that deepens with progress, check + sun-yellow bar when complete; keeps `route.preparation`), notice (yellow, only when reports exist) and daylight (sunset + end of civil twilight, NOAA calculation at the route start, planned day or today, device time zone). With no reports a calm row states that none were found and that this is no confirmation.
- **Moved into "Details & sources" sheet:** guide story, wish coverage, request rows, planning assessment, quality evidence, mapped characteristics, research summary/fit/highlights/limitations, stop sources/original research, highlights, safety notes. Local reports + recheck live in their own sheet. Intent QA stays DEBUG-only. The old stop photo strip was removed (photos now live in the trail).
- **Pager gesture fix:** the map-interaction drag/magnify gestures are only active while the map is the sole page; previously they could swallow page scrolling when a drag started on the photo credit at large text sizes.
- New pure logic: `Services/RouteDetailInsights.swift` (landmarks, trail stops, along-route km, daylight, weather tone).

## Checks

- `xcodebuild build` (TrailMind, iPhone 17 Pro simulator): succeeded.
- New `RouteDetailInsightsTests`: 8/8 passed (Berlin solstice sunsets within 3 min of published times, polar day, landmarks, km offset limit, waypoint order, weather tone, empty badges).
- `RouteCardPhotoUITests/testStopListOpensSourcedMapMarkersForLoopAndPointToPoint`: passed in all three modes (EN loop; DE point-to-point dark mode; largest type + Reduce Motion). Earlier runs exposed the large-text scroll blocking and km chip overflow, both fixed.
- `ReleaseSurfaceTruthTests` weather-gate source assertion updated to the new tile/sheet gate.
- Full `TrailMindTests` run: 1,081 passed, 9 failed. A targeted rerun reproduced the same 9, all outside this change: StoreKit catalog/lifecycle (3, test catalog not exposed in the simulator), research planner/coordinator/client contract expectations (5), and `RoutePlanningEvidenceTests.testNativeConditionCardsRenderAtStandardAndAccessibilitySizes` (crashes rendering the unchanged `RouteLocalConditionsView` without a `TrailTheme` environment). Not fixed here.
- Light and dark simulator screenshots of the detail and the details sheet were reviewed (synthetic offline fixture, unverified route, so no bottom actions shown).
- Remaining UI suites (critical path, research variants, guide story, saved photos) were not re-run.
- Owner device test (2026-11-12): opening a saved route crashed the Debug build with a main-thread stack overflow while SwiftUI instantiated the detail's view-type metadata (the simulator did not reproduce it). Fixed by splitting the valley content into three type-erased groups; keep new sections inside these groups rather than adding them to one long VStack.
- Owner feedback (2026-11-12): taller hero (450 pt) with a 56 pt ridge; caption/dots/source button in one low row. Daylight was shown in the phone's zone (a Yosemite sunset read 1:49 AM in Germany): now uses the route's zone via `MKReverseGeocodingRequest`, only when the phone's zone is implausible for the start longitude, never in UI tests (the UI-test URL fixture stalled navigation while the lookup ran). Weather tile stays behind `ROUTE_WEATHER_ENABLED` (off in Development); the owner's phone build enables it via a command-line build setting.
- Weather gate is now `TrailMindBackendConfiguration.routeWeatherEnabled()` (signed flag plus a reachable backend, including the owner phone lane). Stops without a Commons photo may show a nearby geotagged photo (≤ 600 m), always labelled "Nearby".
- `RouteCardPhotoUITests/testStopListOpensSourcedMapMarkersForLoopAndPointToPoint` is flaky on this branch (2 of 4 recent runs failed, each at a different step); not fixed.
- Not validated: VoiceOver spoken output, live weather/research data.

## Remaining and next action

Owner review on device/simulator. Possible follow-ups: polaroid "fall-in" motion, results-card redesign (mockup 1), dark-mode contrast pass on screenshots, re-running the full UI suite.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.

## Merge review, 2026-11-18

The daylight calculation now anchors sunset and civil dusk to the solar day containing local noon. The planned date label uses the route time zone. Regression coverage includes Auckland during daylight saving and Kiritimati on the opposite side of the longitude discontinuity.

The integrated simulator run reproduced the stop-map UI test tapping the overview before its sheet had finished dismissing (XCTest reported an invalid hit point). The test now waits for dismissal and scrolls the toolbar into reach before tapping. Its marker, source, Dynamic Type and hit-testing assertions remain in place.

## Follow-up review

Daylight now requires a MapKit time zone for the displayed route start. The tile stays hidden when the lookup fails or is pending. Summit and climb positions include the whole polyline, including bends without elevation readings. A missing height interrupts the evidence for a sustained climb. Each displayed stop photo has an independent source action that opens the original and licence in the existing attribution sheet.
