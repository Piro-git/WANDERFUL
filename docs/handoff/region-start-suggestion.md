# Task handoff: suggested start for area-only requests

- Task / branch: region start suggestion / `codex/region-start-suggestion` (from `origin/main` 489a414)
- Status: implemented on the branch (backend + app), draft PR. Live check with the real intent
  model still open (see "Open").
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

- Backend (Node 22.22.3, `backend/`): `npm ci --ignore-scripts`, `npm run build` OK. `npm test`:
  2584 pass, 3 fail, 18 skipped. The 3 failures (`placeDiscovery.test.js` ×2,
  `publicLaneConfigDryRun.test.js`) come from the space in this checkout's path
  ("Application Support" → `%20`); `origin/main` in a path without spaces: 2576 pass, 0 fail.
  New `test/startSuggestion.test.js` passes.
- Root: `node --test backend/quality-gates/routeAcceptance.test.js` 10/10;
  `node backend/scripts/configure-research-app.js --check` verified.
- iOS (Debug, iPhone 17 Pro simulator): `xcodebuild test` with `RegionStartSuggestionTests`,
  `IntentUnderstandingTests`, `TypedMultiDayTests`, `IntentParsingFoundationTests`,
  `IntentReadingTests`: TEST SUCCEEDED, 79 test cases passed, 0 failed. The Mac had about 1 GB
  free disk, so a Release build and the full unit/UI suites were not run yet; they are required
  before merge.

## Open

- Live check with the production intent model (owner prompt above, plus "Halbtageswanderung in
  der Sächsischen Schweiz", "3 Tage im Harz", "Wanderung bei mir"), on a preview or after merge.
- Full iOS pre-merge checks (Debug and Release simulator builds, all unit tests, affected UI
  tests) once there is disk space.
- Possible follow-up: check that the suggested start geocodes inside the named area before using
  it (today an implausible suggestion would surface as a normal location error).
