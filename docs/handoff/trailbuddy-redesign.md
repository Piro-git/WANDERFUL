# Handoff: Trail Buddy redesign

Branch: `claude/trailbuddy-redesign` (based on `e72cd59`, **not yet merged with current `main`**)
Design references: `docs/design/trail-buddy/` (see README there)

## Done (WIP checkpoint 2026-11-09)

- Vector assets: own icons, mascot and mountain scene, light and dark (`Assets.xcassets/Wanderful`).
- Theme tokens: mint, moss, ink and valley green (`TrailTheme.swift`, `WanderfulDesign.swift`).
- Curved tab bar with the raised Plan button (`WanderfulTabBar.swift`). The order is Saved | Plan | Profile, because there is no Explore screen and an empty tab would be a placeholder.
- New `HomeView`. It builds and runs in the simulator in light and dark mode.
- Four UI tests now find tabs by ID (`tab.saved`, `tab.profile`).

## Not verified

- Unit test run on this base (2026-11-09 13:50): several failures. These include `PlannerViewModelResearchGuidedPlanningTests`, `OutdoorAdventurePlanningClientTests`, `StoreKitCatalogTests`, `ReleaseSurfaceTruthTests` and `OutdoorAdventurePlanningCoordinatorTests`. It is not yet known whether they existed before. Compare against the baseline.
- The UI tests have not been run. Typing, voice, the example prompts and tab switching have not been tested by hand.

## Next

1. Merge `origin/main`. Expect conflicts in `HomeView.swift` and `TrailMindApp.swift`, because main changed both. Keep main's new behaviour and apply the new design on top of it.
2. Re-run the unit and UI tests and compare the results with main's baseline.
3. Restyle the results screen (`04`), then the route detail screen (`05`), then navigation (`06`). The navigation guide chat is out of scope until a sourced-facts backend exists.
