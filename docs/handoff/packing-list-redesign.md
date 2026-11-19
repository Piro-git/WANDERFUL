# Task handoff

- Task / branch: packing list redesign / `codex/packing-list-redesign` (stacked on `codex/route-detail-redesign`)
- Status: ready for review – implemented and verified on the simulator
- Last writer: local; active
- Goal: a route-aware, user-oriented packing list in the new valley/sticker look of the route detail. The owner approved the mockup (three screens plus the adaptation table) on 2026-11-13.

## Completed and decisions

- **Look:** the sheet now uses the valley gradient, cream sticker cards with ink outline, white section titles, a sun-yellow done button and Trail Buddy. Sticker colours stay the same in dark mode; only the valley darkens.
- **Route highlights (max. 3):** `PreparationHighlight` promotes items from real route data only:
  - headlamp when the planned start plus duration ends after civil dusk;
  - layers for rain ≥ 0.3 mm/h, below 5 °C or wind ≥ 30 km/h (with the km where rain starts);
  - sun protection at ≥ 25 °C;
  - water with an *estimate* (0.5 l per hour + 0.5 l per 1,000 m climb, ×1.5 in heat, rounded up to 0.5 l).
  The estimate is labelled "Richtwert" and adjustable via a stepper (`PreparationState.waterLitres`, optional, old records load unchanged).
- **No guessing:** `PreparationRouteContext.make` uses only a fresh, available forecast with a planned start. Without one there is no darkness or weather highlight. Instead a quiet hint says to set a start time under Weather. The hint is hidden when the weather feature is off.
- **Sorting by placement:** Wear / In your pack / Overnight / Your additions instead of catalogue groups. The filter shows Open / Packed / All. Items ticked during the current visit stay visible, so a mistaken tap is easy to undo.
- **Activity lists:** trail running and biking now get their own lists (previously empty). Hiking gains "Sturdy, broken-in footwear". New items without an external source have `source: nil`.
- **Departure checks** (`DepartureCheck`, stored as `check.*` statuses) can be ticked, are kept apart from equipment and never count towards packing progress.
- **Recent additions:** the user's own items are remembered locally (max. 8, `PreparationStore.recentAdditions`) and offered as one-tap chips on the next route.
- AI extras, trip style, "not needed" with restore, sources and the planning disclaimer are kept. The unused `HikePreparationCard` was removed.

## Checks

- `build-for-testing` (iPhone 17 Pro simulator, iOS 26.5, one simulator, `-parallel-testing-enabled NO`): succeeded.
- Unit tests `HikePreparationTests`, `PreparationRouteContextTests` and `SavedRouteStoreTests`: 73/73 passed. The earlier SavedRouteStore failures came from a full disk.
- UI tests: both preparation tests in `DynamicEvidenceUITests`, `TrailMindCriticalPathUITests/testTrailBuddyScreensInLightAndDark` and `TrailBuddyRemainingScreensUITests/testSupplementaryDetails` passed. The first run failed once because the trip-style menu was tapped before the list had loaded; the test now waits until the control is enabled.
- Screenshot review with a synthetic late start plus rain and wind (`--trailmind-ui-preparation-context`) in German, light, dark and accessibility XXXL. Two fixes came out of it:
  - The icons on cream stickers used their dark variants in dark mode; they now stay light.
  - At accessibility sizes the header, progress and highlight cards stack vertically.
  - The toolbar Done button is now sun yellow with ink text; white on the mint glass was too weak.
  After these fixes, the preparation unit tests and the two `DynamicEvidenceUITests` were run again and passed.
  At XXXL only the top of the screen was captured, because `simctl` cannot scroll.
- Not covered: VoiceOver spoken output, a real forecast, and the owner test on the phone.

## Remaining and next action

1. Merge into the preview branch and let the owner test on the phone (an existing route with a start time chosen under Weather).
2. Later: let the packing list set the start time itself instead of only showing the hint.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before editing. Main does not include the route-detail redesign or this task yet.

## Merge review, 2026-11-18

Integrated the current German string catalog and verified that all 21 packing-list additions and every current main translation survive the merge. Included the corrected civil-dusk date from the parent route-detail change.

The merge review restored the exclusion action on promoted equipment and the visible estimate and quantity stepper when water appears as an ordinary item. The packing-toggle UI test now exercises both directions from the actual saved state in each language. Before these corrections the combined simulator run passed all 95 selected unit tests and exposed a German packing-toggle assertion on a reused list.

## Rain position and personal-item edits, 2026-11-19

A wet first forecast sample is labelled as rain at the start. Short distances use metres, and displayed positions never round beyond the measured sample. After a personal item is saved under a new name, the on-device suggestions replace the old spelling and deduplicate the new one. Regression tests cover zero, sub-kilometre positions, German formatting, invalid distances and renaming into an existing suggestion.

Compared the branch with main after the route-detail merge. The backend, route prompt parser and hiking route quality engine are identical. Earlier routing review comments concern existing main code outside the packing-list diff.
