# Task handoff

- Task / branch: packing list redesign / `codex/packing-list-redesign` (stacked on `codex/route-detail-redesign`)
- Status: in progress – implemented, unit/UI tests and screenshot review not yet run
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

- `xcodebuild build-for-testing` (iPhone 17 Pro simulator, iOS 26.5): succeeded with no errors.
- Unit tests: the run was stopped because the Mac's disk fell to about 250 MB and parallel simulator clones were filling it. SavedRouteStore file tests failed during that run, most likely because the disk was full; this has not been re-verified. `HikePreparationTests` and the new `PreparationRouteContextTests` have **not run yet**.
- UI tests and the light/dark/large-type screenshot review have **not run**. Existing UI tests rely on the identifiers `preparation.item.*`, `preparation.stay` and the navigation title "Pack & prepare"; all are kept. `preparation.item.water` now sits on the water highlight card.

## Remaining and next action

1. Free disk space, then run `HikePreparationTests`, `PreparationRouteContextTests` and `SavedRouteStoreTests`, plus the preparation UI tests in `DynamicEvidenceUITests`, `TrailBuddyRemainingScreensUITests` and `TrailMindCriticalPathUITests`. Use a single simulator and `-parallel-testing-enabled NO`.
2. Screenshot review: highlights with a late start, the complete state, dark mode and accessibility type sizes.
3. Merge into the preview branch for an owner test on the phone.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before editing. Main does not include the route-detail redesign or this task yet.
