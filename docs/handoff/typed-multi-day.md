# Task handoff: typed multi-day requests

- Task / branch: typed multi-day / `codex/typed-multi-day` (from `origin/main` 876927d)
- Status: round-5 fixes (negated single day, Cancel → Try again keeps a picked start) on the
  draft PR. Local pre-merge checks are recorded below. Live go/no-go #22 is pending.
- Last writer: local pre-merge verification (2026-12-06)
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

## Round 5 (2026-12-06): two follow-up fixes

1. **A negated single-day word is no single-day statement.** "Mehrtägige Wanderung von Eisenach
   nach Blankenstein, keine Tagestour" used to drop the model's `durationDays: 3`, because the
   single-day pattern found "Tagestour" inside "keine Tagestour".
   - Backend `parseIntent.js`: `statesSingleDay` (used by `multiDayCountOrNull` and
     `statedDurationDays`) counts a single-day match only when the text right before it is not a
     negation: `kein/keine/keinen/keiner/keinem/keines`, `nicht als (ein/eine…)`, `nicht
     ein/eine…`, `no`, `not (a/an)`, `isn't (a/an)`, `rather than (a/an)`, `instead of (a/an)`,
     with at most one word in between ("keine einfache Tagestour").
   - App: the same rule in `MultiDayPromptReading.statesSingleDay(in:)`, which
     `requestedDays(in:)` now uses. The patterns are identical; the app checks the text before
     each match because ICU look-behinds must be bounded.
   - Unchanged positives: "Tagestour", "day hike", "eine Tagestour bitte", "1 Tag wandern",
     "Eine nicht lange Tagestour", "keine Tagestour, sondern eine Tagestour".
   - Only `durationDays` (and, beside it, `trailEndpoints`) can change: a "…, keine Tagestour"
     reading minus those keys is byte-identical to the same reading without a day count; the
     main-equivalence fixture tests are unchanged and pass.
   - Tests: backend `multiDayIntent.test.js` (`NEGATED_SINGLE_DAY_PROMPTS`,
     `STATED_SINGLE_DAY_PROMPTS`), Swift `TypedMultiDayTests.testANegatedSingleDayWordIsNoSingleDayStatement`.
2. **Cancel → Try again keeps a picked start on the one-day end question.** After "Plan a one-day
   route instead", the day route's end question holds the picked start only in
   `PendingClarification.retainedSelections` (no `preparedAttempt` yet), so Try again read the
   prompt anew and offered the matching places again.
   - `cancelGeneration` now keeps such a question (no `preparedAttempt`, non-empty
     `retainedSelections`) in `PlanningRecovery.retainedClarification`; `retryGeneration` asks
     it again under a new id with the place kept, like the `awaitsDifferentEnd` path. Nothing
     is looked up; a new end then plans from the picked start.
   - Test: `PlannerViewModelTests.testCancelThenTryAgainOnTheOneDayEndQuestionKeepsThePickedStart`
     (Neustadt: pick start → one-day instead → end question → Cancel → Try again, twice → a new
     end plans; the resolver saw only "Neustadt", "Neustadt Süd", "Wunstorf").
- Not changed (out of scope): a user who types the trail name "Rennsteig" at the multi-day start
  question gets it looked up as on main.

### Round 5 pre-merge checks (2026-12-06)

| Check | Result |
|---|---|
| Fetch and merge current main | Merged `origin/main` `f9de8bc` into `4033eb9`. Tested merge `5d29a45`. Main advanced from `dbc66ee` with four landing-site privacy-page changes. |
| Backend `npm ci --ignore-scripts` (Node 22.22.3) | Passed on branch and main. Removed both dependency directories after testing. |
| Backend `npm run build` | Passed. 589 files on branch and 588 on main. |
| Backend `npm test` | The branch rerun passed 2,576 tests with 18 skips and zero failures. The 60-minute first run passed 2,557 tests with 18 skips and 19 failures, including timeouts and certificate checks. None recurred. Main passed 2,560 tests with 18 skips and zero failures. |
| `node --test backend/quality-gates/routeAcceptance.test.js` | 10/10 passed on branch and main. |
| `node backend/scripts/configure-research-app.js --check` | Passed on branch and main. |
| Debug simulator build-for-testing | Passed (iPhone 17 Pro, iOS 26.5). |
| Full `TrailMindTests` target | Of 1,243 tests, 1,237 passed, 3 skipped and 3 failed. The failures match the known StoreKit simulator baseline. |
| `TypedMultiDayTests` | 21/21 passed, including `testANegatedSingleDayWordIsNoSingleDayStatement`. |
| `PlannerViewModelTests` | 60/60 passed, including `testCancelThenTryAgainOnTheOneDayEndQuestionKeepsThePickedStart`. |
| `TrailMindCriticalPathUITests` | 50/50 passed. The disk guard interrupted two chunks below 1 GB. |
| `TrailBuddyRemainingScreensUITests` | 10/10 passed. |
| `RouteStaysUITests` | 3/3 passed. |
| Release simulator build | Passed. |
| `scripts/verify-release-artifact.sh simulator-app` (45 checks) | 45 passed, 0 failed. |
| Known StoreKit failures | `StoreKitCatalogTests.testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions` (bundled catalog unavailable), `StoreKitTransactionLifecycleTests.testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess` (`notEntitled`), and `StoreKitTransactionLifecycleTests.testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration` (`notEntitled`). |
| Xcode gates and cleanup | Ran one `caffeinate -dimsu`-wrapped Xcode command at a time with parallel testing disabled. Waited for AC power, 1-minute load below 15, at least 3.5 GB free and no running `xcodebuild`. UI chunks used `test-without-building` and contained at most 10 tests. Deleted scratch DerivedData and result bundles. Confirmed simulator shutdown. |
| Completion note | Every unfinished case from the two interrupted UI chunks passed in subsequent runs. The PR remains a draft. |

## Round 4 (2026-12-05): final-review regressions fixed

Merge rule: block only regressions against main. Three blocking findings and one follow-up.

1. **The legacy reading is main's again (backend).** `sanitizeIntent` no longer clears a
   trail-only start or end. "We'll be in New York for 3 days. Plan a 12 km loop starting at the
   High Line." keeps "High Line" for older apps and for "Tagestour". Main deduplicates
   `namedTrails` against the endpoints, so no main field can tell the app that "Rennsteig" is a
   trail. A multi-day reading therefore also carries `trailEndpoints` (the endpoints that are a
   grounded named trail), emitted only next to `durationDays` and only when non-empty. With both
   multi-day-only keys removed, the output is byte-identical to main (same keys, order, values),
   pinned against main's own output in `backend/test/fixtures/multiDayMainSanitizedIntents.json`
   (generated once from `origin/main` 876927d). Raw model readings:
   `backend/test/fixtures/multiDayModelReadings.json`; endpoint outputs:
   `goNoGo22SanitizedIntent.json` (regenerated) and `highLineSanitizedIntent.json`.
   - **App:** `PlannerViewModel.applying(.multiDay, …)` drops a start or end that equals a
     `namedTrails` or `trailEndpoints` entry (`isTrailOnly`), only when the multi-day flow is
     entered (automatic reading, "Mehrtägige Tour", or the picker). A pinned start is never dropped.
   - **#22 with the regenerated fixture:** start "Rennsteig", `namedTrails` [], `trailEndpoints`
     ["Rennsteig"], loop, 432 min, `durationDays` 3 → "Mehrtägige Tour oder Tagestour?";
     "Mehrtägige Tour" asks for the start (Rennsteig never geocoded), then the end; "Tagestour"
     plans main's loop from "Rennsteig" (main's behaviour).
2. **Route limits before a trip length.** `ResearchPromptConstraints` reads limits from the
   original text (exactly main) and masks trip-length phrases only for the limiting-word check,
   offset-preserving, never over a qualifier already read as part of a limit. "15 km max. In
   3 Tagen", "3 Stunden max. …", "500 hm max. …" keep their caps; "Not longer than 3 days" is
   still not asked about.
3. **Cancel → Try again after a refused end.** `PreparedAttempt.awaitsDifferentEnd` marks an
   attempt whose end was refused within 250 m. Retrying (and any resolution of such an attempt)
   brings back the end question with the start kept; the refused end is never looked up again,
   and only a new end that passes validation resumes routing.
4. **"Plan a one-day route instead" keeps a resolved or picked start**, not just its words. The
   start the user gave for the tour wins over the one-day reading's start (for #22 that was the
   trail). `PendingClarification.retainedSelections` keeps the picked start through the one-day
   reading's own end question.

## Round 3 (2026-12-05): ask once instead of guessing (lead decision)

Three review rounds kept finding day hikes that the word rules turned into multi-day tours,
and genuine tours the vetoes dropped. New rule: **a wrong guess may cost the user at most one
tap, never hijack a day hike.** This supersedes the round-2 veto logic below.

| Reading (no route kind picked) | Behaviour |
|---|---|
| Remote, no `durationDays` | exactly main (the local words are never consulted) |
| Remote `durationDays` ≥ 2, no one-day signal | multi-day flow (#22 path: start, then end) |
| Remote `durationDays` ≥ 2 + one-day signal (a loop the model named, ≤ 60 km, ≤ 12 h) | one question "Mehrtägige Tour oder Tagestour?" |
| Local fallback (no remote reading), local reader sees days | the same one question |
| Local fallback, nothing read | exactly main |

- "Tagestour"/"Day route" plans the unchanged reading (main's behaviour); "Mehrtägige Tour"
  applies the multi-day kind. Either answer holds for the attempt (retries too). The two rows
  answer with one tap (no Continue). A late second tap is ignored.
- The app reads a missing model route shape as a loop; `IntentUnderstanding.routeShapeUnstated`
  keeps that default from counting as a loop signal (so the instructed #22 reading, shape null,
  goes straight to the start question).
- Backend `multiDayCountOrNull`: keeps a whole 2–30 count; drops it only when the prompt states a
  single day trip (Tagestour, Tageswanderung, day hike/trip, eintägig, "1 Tag wandern"). The
  regex promotion and the stay/past/date/weather vetoes are removed. The named-trail endpoint
  clearing applies whenever a count is kept, loop-labelled readings included. The instruction
  keeps its null examples (plus "I did a 3-day hike last week", "2 Tage später", "3-day forecast").
- The narrow readers (backend mock `statedDurationDays`, Swift `MultiDayPromptReading`) no longer
  read "1/2 days", "2 / 3 days", "2 Tage später/danach" or "3-day hiking forecast".
- Explicit one day → research: after "Tagestour"/"Plan a one-day route instead" the research
  prompt gets " (ohne Übernachtung)" / " (no overnight stay)", which `wantsRouteStays` already
  honours. No new request field, so it also works against the deployed backend.
- 250 m same-place end: the start (resolved or picked from candidates) is kept, only the end
  selection and text are cleared (`PreparedAttempt.clearing`).
- `ResearchPromptConstraints`: trip-length phrases now consume "not/no longer than", "nicht
  länger als" and ranges ("zwei bis drei Tage", "2-3 days").
- Residual risk (accepted by the design): if the model wrongly counts days on an A-to-B day hike
  with no distance or time, it takes the multi-day flow; with a missing place the question shows
  "Plan a one-day route instead"; with both places typed it plans the same A-to-B route as a
  multi-day tour without a question.
- CI "Backend fixtures" on 6e98376 failed with 60 tests that also fail on main's own CI run
  (merge of #79, run 46991577979, identical names): CI environment, not this branch. Locally 0 fail.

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

Round 4 (2026-12-05; fixes on `d1a7030`, then `origin/main` dbc66ee merged in. Main's new
commits touch only the landing site, docs and a CI workflow, no app or backend file):

- Backend, Node 22.22: `npm ci --ignore-scripts`; `npm run build` (589 files, no failures);
  `npm test` 2,592 tests: 2,574 pass / 0 fail / 18 skipped; `routeAcceptance.test.js` 10/10;
  `configure-research-app.js --check` verified. `node_modules` deleted afterwards.
- Backend main-equivalence: for the #22 and High Line model readings, the endpoint output minus
  `durationDays`/`trailEndpoints` is byte-identical to `origin/main` 876927d's own output
  (pinned fixture), and without a day count it equals main's output exactly.
- iOS Debug build-for-testing succeeded. Unit tests (`TrailMindTests`, iPhone 17 Pro simulator
  iOS 26.5, `-parallel-testing-enabled NO`): 1,241 run, 3 skipped, 3 failures = the 3 known
  StoreKit simulator failures on main; no new failure. (The 1-min load read 49 as this run
  started, directly after the targeted run; it completed in 57 s.)
- UI, **incomplete** because the Mac ran out of disk (free space fell from 4 GB to 0.24 GB as
  swap grew during simulator runs; a guard stopped xcodebuild below 0.4–0.6 GB), and then went
  onto battery power:
  - `TrailMindCriticalPathUITests`: **50/50 passed**: 27 in one run, which the guard stopped
    with no failure, then the other 23 in three chunks with the simulator shut down in between.
  - `TrailBuddyRemainingScreensUITests`: 4/10 passed (`testDarkScreens`,
    `testGermanSavedEmptyState`, `testLanguageChoiceUpdatesContinueButtonBeforeSaving`,
    `testLargestTextScreens`); the other 6 were stopped by the guard before reporting a result.
  - `RouteStaysUITests`: not run.
- **Not run:** Release simulator build and `scripts/verify-release-artifact.sh simulator-app`
  (no AC power, under 1 GB free). Also not run: a manual simulator look, a physical iPhone, the
  live backend.

Round 3 (2026-12-05, branch on `origin/main` 876927d, which had not moved; Mac on AC power,
load checked before each Xcode run):

- Backend, Node 22.22: `npm ci --ignore-scripts`; `npm run build` (589 files, no failures);
  `npm test` 2,590 tests: 2,572 pass / 0 fail / 18 skipped; `routeAcceptance.test.js` 10/10;
  `configure-research-app.js --check` verified. `node_modules` deleted afterwards.
- iOS Debug unit tests (`TrailMindTests`, iPhone 17 Pro simulator iOS 26.5,
  `-parallel-testing-enabled NO`): 1,233 run, 3 skipped, 3 failures = the 3 known StoreKit
  simulator failures on main; no new failure.
- UI: `TrailMindCriticalPathUITests` **50/50 passed** (incl. the XXXL dark visual-QA test that
  timed out in round 2); `TrailBuddyRemainingScreensUITests` 10/10; `RouteStaysUITests`: in a
  first run (cut short by my own 10-minute command limit) the first test after a cold simulator
  start failed (`Fixture hut` not yet on screen, fixture-only screen, no planner code); rerun of
  the class alone: 3/3 passed.
- Release simulator build succeeded; `scripts/verify-release-artifact.sh simulator-app`:
  **45 passed / 0 failed**.
- Not done: manual look at the new question on a simulator, physical iPhone, live backend.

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

- **Before merge, on a Mac with AC power and several GB free:** the 6 remaining
  `TrailBuddyRemainingScreensUITests`, `RouteStaysUITests` (3), the Release simulator build
  and `verify-release-artifact.sh simulator-app` (45 checks).
- A manual look at "Mehrtägige Tour oder Tagestour?" and the multi-day questions (label,
  "Start: X", "Plan a one-day route instead") on a simulator or phone.
- Owner review of the draft PR, then merge (backend deploys from `main`).
- Next live go/no-go must verify on a real iPhone, production lane:
  1. #22 asks "Wo soll die mehrtägige Tour starten?" (or first "Mehrtägige Tour oder Tagestour?"
     if the model still reads a loop of a few hours; record which), then the end, then
     plans the same A-to-B multi-day route as a picked "Mehrtägig" (places to stay only where
     mapped), or an honest failure. Note how the result is labelled; this was not checked live.
  2. "3 Tage von Eisenach nach Blankenstein wandern" plans directly, without a question.
  3. "In 3 Tagen eine 15 km Runde ab Ilsenburg" plans a one-day loop or asks the one question;
     "Tagestour ab Ilsenburg" plans a one-day loop. Record whether the model returns
     `durationDays` for the round-3 day-hike prompts (the instruction says null).
  4. The model actually returns `durationDays` for "Rennsteig in 3 Tagen wandern" (only the
     backend reads that wording).
  5. Long A-to-B legs (for example the whole Rennsteig, ~170 km) may exceed what one research
     route can plan; record the honest failure copy if so.

## Continuation

Fetch `codex/typed-multi-day`, read this file and the PR before editing.
