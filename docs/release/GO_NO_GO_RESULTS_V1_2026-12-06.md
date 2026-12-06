# Functional go/no-go results — V1, session 5 (2026-12-06) and combined verdict

Prompt list and bar: [FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
Earlier sessions: [2026-11-30](GO_NO_GO_RESULTS_V1_2026-11-30.md),
[2026-12-01](GO_NO_GO_RESULTS_V1_2026-12-01.md), [2026-12-02](GO_NO_GO_RESULTS_V1_2026-12-02.md),
[2026-12-03](GO_NO_GO_RESULTS_V1_2026-12-03.md).
Same owner approval and personal test lane as before. This session re-ran #22 after the typed
multi-day change (PR #80, `09f62ef`) and checked that two one-day prompts (#1, #4) did not
regress.

## Verdict

**The bar of 22 is met on the lenient reading only (22 of 25). Strict readings give 19–21.**
Using the latest result for each prompt across sessions 1–5:

| Result | Count | Prompts |
| --- | --- | --- |
| ok | 19 | 1, 2, 3, 4 ¹, 5, 6 ¹, 7, 8 ¹, 9, 10, 11, 12, 14 ², 15, 16 ², 17, 20, 21, 22 ³ |
| honest refusal / clarification (expected) | 3 | 23, 25 (refusal); 24 (clarifying question) |
| error / wrong | 3 | 13, 18, 19 |
| inconclusive | 0 | — |

- ¹ #4, #6 and #8 reached a correct route only after one clarification step: a tap on the
  single offered place (#4, #6), or typing the landmark the prompt already named (#8). If
  #8's question counts as a failure, because it asks for information the prompt already
  gave, the result is **21**.
- ² #14 (79 s, session 3) and #16 (71 s, session 4) are over the "about 60 seconds" bar.
  Counting both as failures gives **20** (or **19** together with #8).
- ³ #22 passes on the realistic section (Hörschel → Oberhof, 63.8 km). The same flow refuses
  the full trail (158.5 km in 3 days) with a **generic** message. See [#22](#22-multi-day).

None of the five sessions returned invented geometry or a route far from the requested place.
The three remaining failures (#13, #18, #19) all happen in the planning or routing step.

Whether this is a **go** depends on how the owner reads footnotes ¹ and ². On the reading
used for sessions 1–4 ("lenient"), V1 is exactly at the bar. Any one of the strict readings
puts it below.

**Owner decision (2026-12-06): GO** on the lenient reading. #13, #18, #19, the #8 extra
question, the #14/#16 latency outliers and the #22 km-per-day copy are post-launch work.

## #22 multi-day

Prompt: "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage".

### What the app did (app code, executed)

1. **Intent** (`200`, 5.5 s): `durationDays: 3`, `routeType: null`, no start, no end, activity
   hiking. No hedge was needed.
2. The app's `PlannerViewModel.multiDayReading` returned `automatic(days: 3)`, so the app went
   **straight into the multi-day flow**. It asked no "Mehrtägige Tour oder Tagestour?" question
   and did not plan a one-day loop.
3. The app asked **"Where should the multi-day tour start?"** and then **"Where should the
   multi-day tour end?"**. Both answers were typed and resolved with the app's resolver:
   - start "Rennsteigparkplatz Hörschel" → trailhead "Hörschel" (Eisenach), resolved;
   - end, run A: "Selbitzbrücke" → settlement "Selbitzbrücke" (Issigau), resolved (the
     trail's eastern end);
   - end, run B: "Oberhof" → settlement "Oberhof", resolved, 48.4 km in a straight line from
     the start.
4. **Planning body:** `routeType: pointToPoint`, start and end, the prompt as typed, no target
   distance and no day count. The multi-day flow has no day-count field, by design (see
   `docs/handoff/typed-multi-day.md`). The prompt already contains "Mehrtägige", so the app
   added no "(mehrtägige Tour mit Übernachtung)" suffix.

### Run A — the full trail: honest refusal, but generic copy

- `422 research_no_acceptable_route` after **18.8 s** (24.4 s including the intent).
- Vercel log (`llm_first_planning_completed`, stage `planner_quality`,
  `diagnosticRouteReason: quality_rejected`): GraphHopper accepted a route of **158.5 km**,
  about **34 h** walking time and **3,203 m** ascent. The quality review then rejected it.
  One route attempt and two selection turns were logged.
- **What the user saw:** "The checked routes did not provide an acceptable match within this
  planning attempt. Try adjusting your request; your hard limits were preserved."
- **Likely reason:** 158 km in 3 days is about 53 km and 11 h of walking per day. That is not
  a realistic hike, so refusing it is correct.
- **Finding:** the refusal is honest but not specific. The bar asks for no generic error.
  **Improvement:** when the quality review rejects a multi-day route for its daily load, say
  so with numbers, for example "158 km in 3 days is about 53 km a day. Choose a section, such
  as Hörschel → Oberhof, or plan more days." The day count is in the prompt and the distance
  is already in the diagnostics.

### Run B — a realistic 3-day section: routed (PASS)

| Measure | Value |
| --- | --- |
| Result | `200`, `state: routed`, `accepted: true`, GraphHopper geometry |
| Time | intent 5.5 s + planning **27.9 s** = **33.4 s**; the two typed answers and geocoding are excluded |
| Distance | **63.8 km** (geometry 63.7 km); about 21 km per day over 3 days |
| Ascent / descent | **1,779 m** / 1,172 m |
| Walking time | 14 h 10 min (GraphHopper, no breaks); about 4.7 h per day |
| Endpoints | start 1.6 m and end 1.3 m from the resolved points; 48.4 km apart |
| Path mix (guide, from map data) | about 95 % paths and tracks, 5 % roads; 90 % unpaved |
| Rennsteig share | 41.6 % of the distance is on OSM ways named "Rennsteig". This is a lower bound, because the trail also uses ways with other names. The app states "Rennsteig: Wegverlauf wird nicht geprüft" (course not checked); quality review `partial` |
| Stops | Rennsteiggrotte (rock, km 16.3), Glöckner (peak, km 23.8); backtracking ratio 0.006 |
| Places to stay | `routeStays.state: available`, coverage `partial`, within 2 km: **12 mapped candidates** (11 huts, 1 campsite "Ferienpark Ebertswiese"). They are OSM huts, with no claim that they can be booked or slept in |
| Alternative | one variant, "fewer stops": 63.1 km, 1,843 m |
| Day stages | none. The app shows one route with places to stay and claims no stages |

Vercel log: one route attempt (accepted), two selection turns (1.9k and 27.4k input tokens),
one quality review, and one current-information call with 4 grounded queries. No warning or
error.

**Judgement:** **PASS**. Typed multi-day now reaches the multi-day flow, asks only for what is
missing (start and end), and plans a real route between them with places to stay. This is
the owner's criterion for #22. The full-trail refusal is recorded as the finding above.

**Caveat:** the user has to choose a realistic section themselves. The app does not suggest
one, and it does not use the "3 Tage" to size the route.

## One-day prompts: no regression

| # | Prompt | Intent | App decision | Plan | Time | Distance vs request | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 15 km Rundwanderung ab Lüneburg mit Aussicht | `200`, loop, 15 km, **no `durationDays`** | `multiDayReading` none → loop; "Lüneburg" resolved | `200` routed | 4.9 + 20.6 = **25.5 s** | 16.4 / 15 km (+10 %) | Viewpoint Loreley on the route (7 m off), Timeloberg; 130 m ascent. The first loop attempt was rejected for backtracking (0.451 against 0.45). The third was accepted. **3 of 3 since PR #79** |
| 4 | 10 km Trailrun im Thüringer Wald bei Oberhof | `200`, loop, 10 km, trail running, start "Oberhof, Thüringer Wald", **no `durationDays`** | `multiDayReading` none, **no multi-day question**; Apple returned only "Waldstraße, Oberhof" → "Which “Oberhof, Thüringer Wald” did you mean?" (1 candidate), tapped | `200` routed | 4.4 + 19.0 = **23.5 s** | 10.0 / 10 km (0 %) | Bergiger Ausblick, Forsthaus Sattelbach, Löffelbühlsfelsen; 246 m ascent; max 2.0 km from the start. Forest wish is a preference only (no coverage item). The same one-tap clarification as in session 4 |

Both stay one-day loops: the intent carries no `durationDays`, the app takes no multi-day
step, and the loops start and end at the same point.

## Run facts

- **Backend:** production serves main `3880ee3` (PR #85), which contains `09f62ef` (PR #80,
  typed multi-day). Deployment `dpl_BufGXUYzvATsUdEHGd2snb6Y3J9P`, READY, checked read-only
  with Vercel `list_deployments`. Every runtime log line of the run carries that deployment
  id.
- **Lane:** personal test lane on the production alias
  `backend-piros-projects-7e6430a1.vercel.app`. The token was read at run time inside the
  process and never printed or written.
- **Requests:** 7 lane requests reached the backend (3 `parse-intent`, 4 `llm-plan-route`),
  between 16:36:09 and 16:41:54 UTC on 2026-12-06, one at a time. One more intent attempt
  failed locally in 0.1 s with a connection error (`URLError`, local certificate setup)
  before it reached the backend (no log line). The lane never answered `429`.
- **Web research skipped, as expected:** every plan returned `webResearchStatus:
  "unavailable"`.
- **No simulator and no xcodebuild.**
- **Retention:** raw responses were kept only in the session's scratch folder, which was
  deleted at the end.

### How the app's flow was run (more faithful than session 4)

The client side ran as one macOS Swift program built from **unmodified source** on this branch
(which contains main `3880ee3`). Session 4 hand-ported the planning body; this session
executed the app's own code:

- `GeocodingService.swift`, `LocationResolution.swift`, `ResearchPromptConstraints.swift`,
  `RoutePromptParser.swift`, `MultiDayPromptReading.swift` and
  `LocationQueryPlausibility.swift`, copied whole;
- from `IntentParsingFoundation.swift`: the remote intent request and response decoding,
  verbatim;
- from `PlannerViewModel.swift`: `multiDayReading`, `applying`, `merge`, `hasOneDaySignals`
  and `isTrailOnly`, verbatim;
- from `DynamicResearchPlanningClient.swift`: `researchPrompt` and `requestBody`, verbatim;
- the model types from `AdventureModels.swift`, verbatim.

A small driver (`IntentValidationService` for the clarification questions,
`RoutePlanningRequest(validatedIntent:)`, `ResearchLedPlanningContext`) called that code and
answered the app's questions the way a user would: typed text for the multi-day start and end,
a tap on the single offered place for #4.

**Remaining differences from the phone:**

- MapKit on macOS with an English system language, not iOS;
- response validation (`RouteEligibilityPolicy`) was not run; responses were judged by hand;
- a fresh install was assumed: no saved profile and no planned start time.

## Latency

| Plan | Intent | Planning | End to end |
| --- | --- | --- | --- |
| #1 ok | 4.9 s | 20.6 s | 25.5 s |
| #4 ok | 4.4 s | 19.0 s | 23.5 s |
| #22 section ok | 5.5 s | 27.9 s | 33.4 s |
| #22 full trail, refused | 5.5 s | 18.8 s | 24.4 s |

All four answers took well under 60 s. Every intent call finished on its primary model call
in under 6 s, with no hedge and no timeout. Session 4's median for successful plans was 42 s.

## Cost

**Prices:** the same source and values as sessions 3 and 4, not fetched again:

- `gemini-3.8-flash`, paid Standard tier:
  - USD 0.75 / 3.75 per 1M input / output tokens through 2026-12-31;
  - USD 1.50 / 7.50 from 2027-01-01.
- Grounding: 5,000 free queries per month, then USD 14 per 1,000.
- Exchange rate: 1 EUR = 1.0856 USD (ECB, 2026-12-02).

**Method:** the same as session 4. Every `provider_call_usage` event (Vercel
`get_runtime_logs`, read-only, read within minutes of each request) was summed per prompt,
including the intent call. No call was aborted this session, so no assumption for aborted
calls was needed.

| Prompt | Gemini calls | Tokens in / out | Grounded queries | € now | € from 2027 |
| --- | --- | --- | --- | --- | --- |
| #1 ok | 6 | 29.3k / 1.1k | 3 | 0.024 | 0.048 |
| #4 ok | 5 | 33.6k / 1.0k | 2 | 0.027 | 0.053 |
| #22 section ok | 5 | 57.8k / 1.1k | 4 | **0.044** | 0.088 |
| #22 full trail, refused | 5 | 58.6k / 1.2k | 2 | 0.045 | 0.089 |
| #22 whole flow (1 intent, 2 plans) | 9 | 112.7k / 2.1k | 6 | 0.085 | 0.170 |

The #22 plans cost about twice as much as the one-day plans because the second selection turn
and the quality review each read about 25k tokens, against 10–14k for a 10–15 km loop. A user
who first tries the full trail and then a section pays for both.

| Per plan | € now | € from 2027 |
| --- | --- | --- |
| Session 5, median of 3 successful plans | **0.027** | 0.053 |
| Session 4, median of 9 successful plans | 0.033 | 0.066 |

### Per month at 30 plans per day

900 plans per month at 2–4 grounded queries each is 1,800–3,600 queries, which is inside the
5,000 free queries. GraphHopper Basic is €69 per month.

| Scenario | Gemini €/month | Grounding | GraphHopper | **Total €/month** | From 2027 |
| --- | --- | --- | --- | --- | --- |
| Session 4 typical (€0.033 per plan) | 30 | 0 | 69 | **99** | 128 |
| Session 5 typical (€0.027) | 24 | 0 | 69 | **93** | 117 |
| Every plan a multi-day section (€0.044) | 40 | 0 | 69 | **109** | 148 |

The session 5 sample is small (3 plans). The session 4 figure remains the planning number.
Not included: Geoapify, Overpass/Wikidata (free tiers) and Vercel Hobby.

## Combined results (latest per prompt)

| # | Latest session | Result |
| --- | --- | --- |
| 1 | 5 | ok (3 of 3 since PR #79) |
| 2 | 3 | ok |
| 3 | 3 | ok |
| 4 | 5 | ok (after one tap) |
| 5 | 4 | ok (1 run) |
| 6 | 4 | ok (after one tap) |
| 7 | 1 | ok |
| 8 | 4 | ok after a clarification that re-asks the named landmark |
| 9 | 3 | ok |
| 10 | 4 | ok |
| 11 | 3 | ok |
| 12 | 3 | ok |
| 13 | 4 | wrong (`422`, no connection) |
| 14 | 3 | ok (partial; 79 s) |
| 15 | 4 | ok |
| 16 | 4 | ok (71 s) |
| 17 | 3 | ok |
| 18 | 4 | wrong (`422` ×2, no acceptable bike loop) |
| 19 | 4 | wrong (`422`, honest loop message) |
| 20 | 1 | ok |
| 21 | 1 | ok (partly; "tomorrow morning" dropped) |
| 22 | 5 | ok: multi-day flow → 63.8 km section with places to stay; the full trail gets a generic refusal |
| 23 | 1 | honest refusal |
| 24 | 3 | honest clarification |
| 25 | 1 | honest refusal |

## Next

1. **Make V1 clear the bar on a strict reading:** fix one of #13, #18 or #19, or remove one
   clarification step (#8 first). The causes and fix options are unchanged from
   [session 4](GO_NO_GO_RESULTS_V1_2026-12-03.md#still-failing--most-likely-causes).
2. **#22 copy:** replace the generic refusal for an unrealistic multi-day distance with the
   km-per-day explanation and a suggestion to pick a section or add days.
3. **Re-confirm** #5 (one routed run), and the 60 s bar on #14 and #16.
4. **German-language iPhone run** for #4 and #6. Both single-candidate questions may depend on
   the system language.
