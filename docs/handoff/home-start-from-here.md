# Task handoff

- Task / branch: "From here" button on Home · `codex/home-start-from-here` (from `codex/planning-composer-redesign`, which contains current `main`)
- Status: in progress (draft)
- Last writer: local Mac
- Goal: one central button that plans three loops from the phone's current position, with an intuitive distance choice so the results don't vary wildly when no distance was typed.

## Completed and decisions

- **Home:** a "Start from here / 3 loops from your location" row sits in the prompt card right under the text field (`home.fromHere`).
- **Sheet** (`StartFromHereView`): Trail Buddy greeting, an activity picker (hike, trail run, bike), and a distance card with a large km value, −/+ buttons, a slider and four presets for each activity. A pace hint ("about 2 h 30 min at 4 km/h") names its assumed pace, so it isn't presented as a route fact. The online-planning consent card/status and the build button work the same as in the composer.
- **Defaults:** activity and distance come from the Trail Profile when it has them; otherwise hike 10 km, trail run 8 km, bike 25 km. Changing the activity resets the distance to that activity's typical value. Ranges: 3–30 km on foot, 10–100 km by bike (5 km steps).
- **Location:** `CoreLocationCurrentLocationService` asks for When In Use permission, reads the position once (`requestLocation`) and names the nearest town via `MKReverseGeocodingRequest`. The town name goes into the prompt ("Plan an approximately 12 km hiking loop from Ilsenburg"), the exact coordinate is the start.
- **Planner:** `startPlanning(prompt:pinnedStart:)` uses the pinned candidate as the start instead of geocoding the name (legacy routing, research path and online planner all receive the coordinate). A normal typed request or `reset()` clears it. The route shape is forced to loop.
- **Privacy copy:** the When In Use string (Info.plist, release contract, `TrailMindPermissionCopy`) and the About "Device location" entry now also cover the one-time read for "From here".
- If the position can't be named (no reverse-geocoding result), the sheet says so instead of routing from raw coordinates.

## Checks

- `xcodebuild build-for-testing` (iPhone 17 Pro simulator, iOS 26.5): succeeded.
- Passed: `StartFromHereRequestTests` (6), `PlannerViewModelTests/testFromHereRoutesFromTheDevicePositionWithoutGeocodingThePlaceName`, `PrivacyReleaseContentTests`.
- Failed, environment-dependent: `testTypedRequestAfterFromHereGeocodesAgain` and the existing `testMultipleVerifiedSuggestionsRemainInOneSuccessState`, both on the geocoded path, where the stub router receives no request. The local ignored `Configuration/PersonalTest.xcconfig` turns on live research planning (see the planning-composer handoff). Rerun both without it before merging.
- Run tests with `-parallel-testing-enabled NO` on this Mac: parallel testing clones the simulator (about 5 GB per clone) and filled the disk.
- Not validated: real device permission prompt, reduced-accuracy location, VoiceOver, German copy on device.

## Remaining and next action

Owner review on device. Possible follow-ups: optional wish chips (views, forest, water) on the sheet; a UI test with a stub location provider.
