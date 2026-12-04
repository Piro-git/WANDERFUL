# Task handoff: typed multi-day requests

- Task / branch: typed multi-day / `codex/typed-multi-day` (from `origin/main` 876927d)
- Status: review findings fixed (draft PR); live go/no-go #22 not yet re-run
- Last writer: local (review-fix round, 2026-12-04); active
- Goal: owner decision 2026-12-03. A typed or spoken multi-day request (go/no-go #22,
  "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage") takes the existing multi-day flow
  (today only reachable through the route-type picker) instead of a silent one-day loop.

## Completed and decisions

- **Detection = backend field first, narrow local reading as the net.**
  - Backend: the intent schema gains a nullable `durationDays` (number 2–30). The model is told
    when to fill it, with two examples ("Hexenstieg in 4 Tagen" → 4; "In 3 Tagen eine Runde" → null,
    a date). `sanitizeIntent` keeps a whole number 2–30, drops it when the prompt states a day
    trip ("Tagestour", "day hike", "1 Tag"), and emits the key **only on multi-day intents**
    (like the bike fields), so every other response and receipt is byte-identical. The
    deterministic mock parser fills it from `statedDurationDays`.
  - App: `IntentUnderstanding.requestedDays` comes from `durationDays` (lenient decoding: a
    non-number reads as absent and never fails the reading; older backends simply omit it).
    `MultiDayPromptReading` mirrors the backend rule parser in Swift for answers without the field.
    It never reads "in 3 Tagen" / "in 3 days" (could be a date), hours or km; a stated day trip wins.
- **Routing:** `PlannerViewModel.applying` treats "no picked kind + requested days" as a picked
  "Mehrtägig". An explicit picker choice (and Start-from-here's loop) still wins. For `.multiDay`
  it also: drops a start that is only a named trail (session 4 started on a *street* called
  Rennsteig), and drops a target duration over 1,440 min (the research contract rejects it).
  It now forwards `preferredResearchExperiences` and `maximumElevationGainMeters`, which the
  picker path used to drop.
- **One question per missing place:** for `.multiDay` the existing clarification screen asks
  "Where should the multi-day tour start?" / "…end?" (DE: "Wo soll die mehrtägige Tour
  starten/enden?") with the supporting line "Multi-day tours run from a start to a different
  destination, with mapped places to stay where available." Start and end typed → no question.
  #22 (no real start or end) asks twice: start, then end.
- No day count travels to the planning request: the multi-day flow has no such field. The
  user's own words (and the existing "(mehrtägige Tour mit Übernachtung)" suffix) still reach
  the research planner. No stages are claimed anywhere.

## Review round 2 (2026-12-04): what changed

Two reviews blocked the PR. Owner rule: ordinary day hikes must never behave worse than on main.

1. **No local override of remote readings.** `PlannerViewModel.requestedDays(in:)`: a `remoteAI`
   parse is decided by the backend's `durationDays` alone; the local reader runs only for
   `localRuleBased` parses (no remote reading). The local reader (`MultiDayPromptReading`) and
   the backend rule parser (`statedDurationDays`) now require the days to describe the outing
   itself ("3 Tage wandern", "3-tägige Wanderung", "Mehrtageswanderung", "3-day hike",
   "multi-day trek"); a single-day veto ("Tagestour", "day hike", "1 Tag wandern", folded
   umlauts: "eintagig") that ignores "1 Tag Pause"; never a decimal ("1.5 days" was read as 5).
   Backend `multiDayCountOrNull` drops a model count unless the outing wording confirms it when
   the reading is a loop or the days describe a stay/holiday, the past ("vor/seit N Tagen",
   "N days ago", "die letzten N Tage"), a date ("in about N days"), weather/ticket/festival, or
   "heute/today"; fractions never count. The model instruction gained these null examples.
   Shared day-hike regression list: `DAY_HIKE_PROMPTS` (backend test) = `dayHikePrompts` (Swift).
2. **#22 evidence kept.** `sanitizeIntent` clears a start/end that is only a grounded named trail
   when `durationDays` is set, so the trail stays in `namedTrails`; day hikes are unchanged.
   `backend/test/fixtures/goNoGo22SanitizedIntent.json` is the real endpoint output (stubbed
   provider); the Swift planner test decodes that file through the production parsing stack.
3. **Trip length is no route limit.** `ResearchPromptConstraints` sets aside "über drei Tage",
   "over 3 days", "höchstens 3 Tage", "zwei Übernachtungen" before reading limits;
   `ResearchLedPlanningContext` drops a duration bound > 1,440 min (contract maximum).
4. **Route idea kind scoped to its attempt.** `startPlanning(prompt:routeType:)`; the example no
   longer writes the shared picker; Start Over / a new request clears it.
5. **No trap on `1e100`.** `MultiDayPromptReading.wholeDays` checks finiteness, wholeness and
   2…30 on the Double before `Int(...)`.
6. **UX.** Multi-day questions show a "Multi-day" label (not "One quick detail"), the end
   question shows "Start: X", a plain secondary "Plan a one-day route instead" (only when the
   words alone made it multi-day; plans the original one-day reading), and an end equal to the
   start (by text, or resolving within 250 m) is asked again with a clear message.
7. **Copy.** DE: "Mehrtägige Touren führen vom Start zu einem anderen Ziel. Übernachtungsorte
   zeigen wir nur, wo sie kartiert sind." EN equivalent.

## Checks

Round 2 (2026-12-04, branch on `origin/main` 876927d, which had not moved):

- Backend, Node 22.22: `npm ci --ignore-scripts`; `npm run build` (589 files, no failures);
  `npm test` 2,587 tests: 2,569 pass / 0 fail / 18 skipped (round 1: 2,565 pass);
  `routeAcceptance.test.js` 10/10; `configure-research-app.js --check` verified.
- iOS Debug unit tests (`TrailMindTests`, iPhone 17 Pro simulator, iOS 26.5,
  `-parallel-testing-enabled NO`) on the final code: 1,225 run, 3 skipped, 3 failures = the 3
  known StoreKit simulator failures on main (`StoreKitCatalogTests` ×1,
  `StoreKitTransactionLifecycleTests` ×2); no new failure.
- UI tests, **incomplete**: `RouteStaysUITests` 3/3 passed; `TrailMindCriticalPathUITests`: 10
  passed in a first run (code before the last small "one-day keeps the given start" change) and
  2 visual-QA tests passed on the final code, while `testAppStoreVisualQAAtAccessibilityXXXLInDarkIncreasedContrastReducedMotion`
  failed both times with "Timed out while synthesizing event" (a swipe), followed by
  "(ipc/mig) server died". This happened while the Mac was overloaded (disk briefly full, then
  load average 30–108, standard visual-QA tests taking 56 min instead of 56 s), so it reads as
  an environment fault, not yet proven. The rest of the critical-path class did not run.
- **Not completed:** Release simulator build (stalled in `actool` for 2 h under the same load)
  and `verify-release-artifact.sh simulator-app`. Earlier this round's code compiled in Debug.
- Round 1 results (before these fixes) are in the PR history.

## Remaining and next action

- On a healthy Mac: Release simulator build, `verify-release-artifact.sh simulator-app` (45),
  the full `TrailMindCriticalPathUITests` class (recheck the XXXL dark visual-QA test) and the
  multi-day clarification by hand (label, "Start: X", "Plan a one-day route instead").
- Owner review of the draft PR, then merge (backend deploys from `main`).
- Next live go/no-go must verify on a real iPhone, production lane:
  1. #22 asks "Wo soll die mehrtägige Tour starten?" (not a 27 km loop), then the end, then
     plans the same A-to-B multi-day route as a picked "Mehrtägig" (places to stay only where
     mapped), or an honest failure. Note how the result is labelled; this was not checked live.
  2. "3 Tage von Eisenach nach Blankenstein wandern" plans directly, without a question.
  3. "In 3 Tagen eine 15 km Runde ab Ilsenburg" and "Tagestour ab Ilsenburg" still plan one-day loops.
  4. The model actually returns `durationDays` for "Rennsteig in 3 Tagen wandern" (only the
     backend reads that wording).
  5. Long A-to-B legs (for example the whole Rennsteig, ~170 km) may exceed what one research
     route can plan; record the honest failure copy if so.

## Continuation

Fetch `codex/typed-multi-day`, read this file and the PR before editing.
