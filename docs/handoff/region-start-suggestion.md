# Task handoff: suggested start for area-only requests

- Task / branch: region start suggestion / `codex/region-start-suggestion` (from `origin/main` 489a414)
- Status: implemented and locally checked (backend + app), draft PR #87. Live check with the real
  intent model still open (see "Open").
- Last writer: local Mac session (2026-12-07)
- Goal: owner report 2026-12-07. "Ich möchte in der Sächsischen Schweiz mit ein paar Freunden
  wandern gehen, am besten 3 Tage oder so" asked for a start (and then an end) although the owner
  has no preferred start. When a request names only an area ("Sächsische Schweiz", "Harz"), the
  AI should pick the start that best fits the wishes (highlights, paths, views, reachability)
  and plan directly. Must be fixed before launch.

## Cause

- App: `IntentValidationService` needs a start and a different end for a multi-day tour, and a
  start for a journey. A loop in an area started at the area's own name ("Sächsische Schweiz"),
  which location resolution then refuses as "not specific enough".
- Backend: the intent prompt forbids inventing places, and `groundedLocationOrNull` drops any
  location the user did not write. Nothing could suggest a start.
- Backend repair turned "3 Tage in <area> wandern" (no shape) into a loop around the area's name,
  so the app first asked "multi-day or day route?".

## Decisions

- **Separate field, never the user's place.** The intent schema gains a nullable
  `startSuggestion {startLocationQuery, endLocationQuery|null, reason|null}`. The model fills it
  only when the user names an area but no start (not for "near me", not without an area).
  `startSuggestionOrNull` keeps it only when the user's reading has no start (a loop start that
  just repeats the area counts as none), the area is grounded in the prompt, the start is not
  the area itself and not the user's own destination; the end only for multi-day trips or
  journeys and only when it differs from the start. Texts are bounded (160) and cleaned. The key
  is emitted only when kept, so every other response is unchanged.
- **Multi-day in an area is not an inferred loop.** `repairIntent` no longer turns a shapeless
  multi-day request in an area into a loop, so the app takes the multi-day flow directly.
- **App applies, then shows it as a suggestion.** `PlannerViewModel.applyingStartSuggestion`
  runs after `applying` (initial understanding, the "multi-day tour" answer, and the one-day
  fallback). It fills a missing start (or one equal to the area) and, for non-loops, a missing
  end. A start the user wrote, a pinned "From here" start and a typed answer always win; an
  answered place clears the "suggested" label (`merge`). `IntentUnderstanding` records
  `suggestedStartInUse` / `suggestedEndInUse`.
- **UI:** `IntentUnderstandingView` shows "Vorgeschlagener Start: X" (or "Vorgeschlagen: Start X ·
  Ziel Y"), the model's short reason, and "Vorschlag, weil du keinen Startort genannt hast. Nenne
  einen Ort, um woanders zu starten." on the planning screen and with the results. Nothing is
  shown as verified; research and routing still check the real places.

## Checks run (2026-12-07)

`origin/main` = 489a414 (base, unchanged), so there was nothing to merge in.

- Backend on the branch, Node 22.22.3, checkout path without spaces: `npm ci --ignore-scripts`,
  `npm run build` OK; `npm test` 2587 pass, 0 fail, 18 skipped. (In the main checkout under
  "Application Support", 3 path tests fail on every branch because of the space → `%20`.)
- Root: `node --test backend/quality-gates/routeAcceptance.test.js` 10/10;
  `node backend/scripts/configure-research-app.js --check` verified.
- iOS Release simulator build (`generic/platform=iOS Simulator`): BUILD SUCCEEDED.
- iOS Debug, all unit tests (`TrailMindTests`, iPhone 17 Pro sim): 1257 run, 77 failing test
  cases. The same 77 fail on `origin/main` on this Mac (AppEnvironment, OutdoorAdventurePlanningClient,
  PlannerViewModel, PlannerViewModelResearchGuidedPlanning, StoreKit), so the branch adds no new
  failure. They come from this Mac's local configuration (built bundle id
  `com.piroscheibe.wanderful.local`, research/planning flags), not from this change. The new and
  directly affected suites pass (RegionStartSuggestion, IntentUnderstanding, TypedMultiDay,
  IntentParsingFoundation, IntentReading: 79/79).
- iOS UI tests (affected: location clarification and From here): German missing-location
  clarification, missing-location clarification without network, research clarification, From
  here loop suggestions passed. `testClosingStartFromHereIgnoresLateLocationAndLeavesHomeUsable`
  fails on the branch and on `origin/main` alike.
- Disk on this Mac stays between 0.1 and 2 GB free; one full unit run hit "No space left on
  device", which is why the comparison with main was done per failing class.

## Open

- Live check with the production intent model (owner prompt above, plus "Halbtageswanderung in
  der Sächsischen Schweiz", "3 Tage im Harz", "Wanderung bei mir"), on a preview or after merge.
- Possible follow-up: check that the suggested start geocodes inside the named area before using
  it (today an implausible suggestion would surface as a normal location error).
