# Functional go/no-go results — V1, session 4 (2026-12-03) and combined verdict

Prompt list and bar: [FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
Earlier sessions: [2026-11-30](GO_NO_GO_RESULTS_V1_2026-11-30.md),
[2026-12-01](GO_NO_GO_RESULTS_V1_2026-12-01.md), [2026-12-02](GO_NO_GO_RESULTS_V1_2026-12-02.md).
Same owner approval and personal test lane as before. What is new in this session is that
starts are resolved with Apple's MapKit search instead of Nominatim (see
[how faithful](#app-faithful-start-resolution)).

## Verdict

**NO-GO, one prompt short.** Using the latest result for each prompt across sessions 1–4:

| Result | Count | Prompts |
| --- | --- | --- |
| ok | 18 | 1, 2, 3, 4 ¹, 5, 6 ¹, 7, 8 ¹, 9, 10, 11, 12, 14 ², 15, 16 ², 17, 20, 21 |
| honest refusal / clarification (expected) | 3 | 23, 25 (refusal); 24 (clarifying question) |
| error / wrong | 4 | 13, 18, 19, 22 |
| inconclusive | 0 | — |

**21 of 25 pass on a lenient reading. The bar is 22.**

- ¹ #4, #6 and #8 reached a correct route only after one clarification step: a tap on the
  single offered place (#4, #6), or typing the landmark the prompt already named (#8). If
  #8's question counts as a failure, because it asks for information the prompt already
  gave, the result is **20**.
- ² #14 (79 s, session 3) and #16 (71 s) are over the "about 60 seconds" bar. Counting both
  as failures gives **18–19**.

Every reading is below 22. All four failures happen in the planning or routing step. None
is an intent timeout, and none returned invented geometry.

### How #22 is judged

The bar accepts "an honest, specific 'can't plan this'" only for the prompts marked
*expected refusal*. Only #24 is marked *expected clarifying question*. #22 ("Mehrtägige
Wanderung auf dem Rennsteig, 3 Tage") is marked "multi-day handling" and is neither. A
clarifying question therefore does **not** count as a pass for #22. It would count only if
the question led to a multi-day plan.

Session 3 counted #22's "Where should the route start?" as a pass, with a footnote. Under
this reading it is a failure. Session 4 did not ask a question anyway:

1. The first try returned the generic "Outdoor-adventure planning is temporarily busy"
   (`429` from the routing stage).
2. The app's "Try again" returned a 27.3 km **one-day** loop. The only reference to the
   multi-day wish is the note "Mit Kartendaten nicht prüfbar: Mehrtageswanderung" ("not
   checkable with map data: multi-day hike").

Result: **wrong**.

### What PR #79 changed in practice

- **#1 Lüneburg now passes (2 of 2).** The model's `search_places` calls were valid both
  times. No `search_schema` failure and no warning or error was logged during the session,
  so the new repair turn was never needed. It is still unexercised in production.
- **#19 still fails, but with the new copy:** "The checked routes repeated too much of the
  same path to count as a loop. Try a different trailhead or distance, or plan a one-way
  route." This is honest and specific, but #19 is not an expected-refusal prompt.
- **#5 Leipzig routed (1 of 1).** It was expected to fail, because bike loops are
  unchanged. It ran from Apple's city-centre point, which differs from the Nominatim
  point used before. One run is not enough to call it fixed.

## Run facts

- **Backend:** production serves main `876927d` (PR #79), deployment
  `dpl_P3WccqmozvPk7MfoMo4rSfGhqiE9`, READY. Checked read-only with Vercel
  `list_deployments` before the first request. Every runtime log line of the run carries
  that deployment id.
- **Lane:** the URL in the owner's `PersonalTest.xcconfig` is the project's production
  alias `backend-piros-projects-7e6430a1.vercel.app`. It serves the same production
  deployment as `backend-zeta-amber-69.vercel.app`, and both answered `/healthz` with
  `{"status":"live"}`. The token was read at run time and never printed.
- **Requests:** 29 lane requests (14 `parse-intent`, 15 `llm-plan-route`) between
  23:12:16 and 23:28:00 UTC on 2026-12-02 (00:12–00:28 CET, 2026-12-03). Sent one at a
  time. The lane never answered `429` itself.
- **Power:** the Mac was on AC power with `caffeinate` running.
- **Web research skipped, as expected:** every plan returned `webResearchStatus:
  "unavailable"`.
- **No simulator and no xcodebuild:** about 2 GB of disk was free.
- **Retention:** raw responses were kept only in the session's scratch folder, which was
  deleted at the end.

## App-faithful start resolution

The iOS app resolves the start in `PlannerViewModel.resolveLocationCandidate`
(`TrailMind/ViewModels/PlannerViewModel.swift`). It calls `LocationResolutionService`
with `NativeGeocodingService` (`TrailMind/Services/GeocodingService.swift`,
`TrailMind/Services/LocationResolution.swift`). For the start it sends `MKLocalSearch` with:

- `naturalLanguageQuery` = the intent's `startLocationQuery`, or `regionQuery` when the
  start is missing;
- `resultTypes` = `[.address, .pointOfInterest]`;
- no search region.

The end is searched within 150 km of the start. The results then go through the app's
broad-region list, semantic classification, scoring (auto-resolve at ≥ 0.72 with a margin
of ≥ 0.12) and clarification policy.

**What the emulation ran:** a scratch Swift script, run with
`swift -default-isolation MainActor` (the app's default isolation). Nothing was built in
Xcode.

- It contains **unmodified copies** of `GeocodingService.swift`, `LocationResolution.swift`
  and `ResearchPromptConstraints.swift` from this branch, plus four stub types copied from
  the app: `GeoPoint`/`Coordinate`, `TrailRouteType`, `ActivityType` and
  `IntentMissingField`.
- It calls the same `MKLocalSearch` on macOS 26. It prints the candidates, the ranking and
  the app's decision: resolve, or ask which question.
- The resolved coordinate went into the planning request.

**The requests:**

- **Intent:** the body follows `RemoteAIIntentParsingProvider`: `prompt`, `locale` (the
  app's prompt heuristic) and `userLocationHint: null`.
- **Headers:** `Authorization: TrailMindRouteSession <token>` and `X-TrailMind-Request-ID`.
- **Planning body:** a port of `BackendDynamicResearchPlanningClient.requestBody`,
  including:
  - `RoutePlanningRequest(validatedIntent:)` loop defaults (for example, #22's 432 min →
    29 km);
  - the intent repair (region → start);
  - `retainExplicitEndpointTargets` for point-to-point;
  - the bike fields (`bikeType`, `clientFeatures`);
  - the filtered `understanding`.
- **Origins:** `distanceOrigin` and `preferenceOrigin` were derived by hand from
  `RoutePromptParser`'s keyword rules. For example, "Aussicht", "Wald" and "Lake" count as
  stated preferences. "8 mile" does **not** count as a stated distance, because the
  parser has no mile pattern.
- **Constraints:** prompt constraints come from the verbatim `ResearchPromptConstraints`.
- **User actions:**
  - single-candidate clarifications were answered by tapping the offered place (#4, #6);
  - #8's broad-region question was answered by typing "Basteibrücke", which the app
    re-resolves without a new intent call;
  - "Try again" was emulated as an identical planning request, because `retryGeneration`
    reuses the prepared attempt (#18, #22).

**Where it differs from the phone:**

1. **MapKit on macOS, not iOS.** The same service, but results can differ slightly by
   platform.
2. **English system language (en-DE).** MapKit returned "Munich" for "München". The app's
   exact-name scoring then missed (score 0.42), so it asked a clarification question. A
   German-language iPhone would most likely auto-resolve #6. Other results may also depend
   on the system language.
3. **Hand-built parts.** The planning-body port and the explicitness flags are
   reimplemented from the source, not executed. Response validation (`validate`,
   `RouteEligibilityPolicy`) was not run; responses were judged by hand.
4. **Assumed state.** A fresh install: no saved hiking profile, no planned start time,
   and a UI language that matches the prompt.

## Session 4 results

Time = intent call + planning call, as the client saw them. Geocoding and user taps are
excluded. Distances are GraphHopper-measured. In every route, the geometry length is within
1.3 % of the reported distance, and loops start and end within 2 m of the resolved start.

| # | Prompt (short) | Apple start (app decision) | Result | Time | Distance vs request | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 15 km Rundwanderung ab Lüneburg (run 1) | "Lüneburg" → resolved | ok | 24.2 s timeout → retry 13.2 + 27.4 = 41 s (**65 s** with the timeout) | 16.2 / 15 km (+8 %) | First intent `504` (both hedged calls hung). Viewpoint Loreley on the route; Timeloberg; 109 m ascent |
| 1 | same (run 2) | resolved | ok | 11.3 + 26.3 = **38 s** | 17.3 / 15 km (+15 %) | Butterberg, Kalkberg, Loreley; 128 m |
| 4 | 10 km Trailrun bei Oberhof | "Oberhof, Thüringer Wald" → Apple returned only "Waldstraße, Oberhof" (score 0.48) → **"Which … did you mean?"**, 1 candidate; tapped | ok | 14.9 + 27.3 = **42 s** | 9.6 / 10 km (−4 %) | Schützenberg, Pfanntalskopf, Gabelkopf; 216 m; max 1.8 km from start. Forest wish not reported (preference only) |
| 8 | Sächsische Schweiz, Basteibrücke | "Sächsische Schweiz" is on the app's broad-region list → **"Wo im Gebiet „Sächsische Schweiz“ soll die Wanderung starten?"**; typed "Basteibrücke" → resolved on the bridge (50.9619, 14.0725) | ok after clarification | 19.1 + 33.0 = **52 s** | 12.3 / 10 km default (+23 %, stated) | Starts and ends at the Basteibrücke; Gamrig, Hocksteinaussicht; 526 m. The intent had put "Basteibrücke" in `mustVisitPlaces`, not in the start |
| 18 | Gravel ride around Lake Constance, 60 km | "Lake Constance" → one candidate with locality Hard (AT), 47.516, 9.654 → classified as a settlement → **resolved, no question** | **wrong** ×2 | 5.2 + 33.7 = 39 s; retry 28.0 s | — | `422 research_no_acceptable_route`, generic copy. Rejections: soft distance deviation; backtracking 0.78 and 0.63 against 0.45; stop snap 153 m against 150 m. The start no longer failed, but bike-loop acceptance did, as in #5 |
| 22 | Rennsteig, 3 Tage | Intent: **loop**, start "Rennsteig", 432 min → Apple: a street "Rennsteig" in Zella-Mehlis → resolved | **wrong** | 7.2 + 13.3 s → `429`; retry 35.4 s | 27.3 km vs 29 km derived from 432 min | 1st: "temporarily busy" (`rate_limited` in the routing stage, most likely the GraphHopper free tier after several 29 km attempts). Retry: one-day loop via Kaltenbrunner Stein, Köpfchen and Schneekopf; 794 m; 6 h 19 min. Multi-day only noted as "not checkable with map data" |
| 6 | Leichte Wanderung mit Kindern bei München, 6 km | "München" → MapKit "Munich" (score 0.42, English system language) → "Which “München” did you mean?"; tapped | ok | 12.2 + 29.8 = **42 s** | 6.8 / 6 km (+13 %) | Englischer Garten: Monopteros, Kleinhesseloher See; 37 m ascent (easy) |
| 10 | 8 mile trail run near Boulder | "Boulder, Colorado" → resolved | ok | 16.6 + 10.6 = **27 s** | 12.9 / 12.87 km (+1 %) | Red Rocks, Flagstaff Mountain, Chautauqua; 611 m |
| 15 | 10 km loop from Katoomba | "Katoomba, Blue Mountains" → resolved | ok | 9.8 + 19.9 = **30 s** | 9.3 / 10 km (−7 %) | Jamieson Lookout, Duke & Duchess of York Lookout; 411 m |
| 13 | Zermatt → Riffelsee | Both resolved: Zermatt, and Riffelsee at 45.983, 7.762 | **wrong** (again) | 16.9 + 8.1 = 25 s | — | `422`, generic copy. GraphHopper `route_connection_not_found` on both attempts, now with Apple's endpoints |
| 16 | 15 km trail run from Llanberis | "Llanberis, Snowdonia" → resolved | ok (slow) | 7.8 + 62.7 = **71 s** | 17.2 / 15 km (+15 %), plus a 12.2 km alternative | Moel Eilio, Foel Goch; 1,142 m. One planner turn took 26 s at the model; two quality reviews |
| 5 | 40 km Radtour ab Leipzig, flach | "Leipzig" → resolved (city centre) | ok | 7.6 + 40.9 = **48 s** | 39.6 / 40 km (−1 %) | 171 m ascent; Rosentalturm, Rückmarsdorfer Halde; off-network stops stated. 4 planner turns; the first loops were rejected for backtracking (0.67) and a stop 108 m off the path |
| 19 | 20 km day hike in Yosemite Valley | "Yosemite Valley" → resolved | **wrong** (again) | 12.8 + 22.9 = 36 s | — | `422` with PR #79's loop copy (honest, specific). 6 planner turns; backtracking 0.80–1.00, stops 147–283 m off the path |

## Combined results (latest per prompt)

| # | Latest session | Result |
| --- | --- | --- |
| 1 | 4 | ok (2 of 2) |
| 2 | 3 | ok |
| 3 | 3 | ok |
| 4 | 4 | ok (after one tap) |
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
| 22 | 4 | wrong (busy error, then a one-day loop) |
| 23 | 1 | honest refusal |
| 24 | 3 | honest clarification |
| 25 | 1 | honest refusal |

## Still failing — most likely causes

1. **#22, multi-day:** the app cannot reach multi-day from a typed prompt. The app's intent
   decoder accepts only `loop` and `pointToPoint`
   (`RemoteAdventureIntentResponse.routeTypeValue` in
   `TrailMind/Services/IntentParsingFoundation.swift`). Multi-day is reached only through
   the route-type picker (`PlannerViewModel.applying`). "3 Tage" therefore becomes a
   432-minute single loop.
   - Fix options: map "Mehrtägig / N Tage / multi-day" to the multi-day flow, or answer
     honestly that typed multi-day trips are not supported and point to the picker.
   - "Rennsteig" also resolved to a street of that name rather than to the trail.
2. **#18 and #19, loop acceptance:**
   - Both fail on the loop backtracking limit (0.45) and the stop snap/approach limits
     (100–150 m).
   - Bike loops still get no repair (#18). "Around Lake Constance, 60 km" cannot literally
     circle a lake about 270 km round.
   - #19's message is now specific. #18 still gets the generic "did not provide an
     acceptable match … adjust your request", because its rejections are mixed.
   - An honest out-and-back or one-way offer would serve both.
3. **#13, no GraphHopper connection Zermatt → Riffelsee,** with Apple's endpoints too. The
   hypothesis from session 3 is unchanged: the `foot` profile excludes `sac_scale` ≥ T2.
   Try the `hike` profile. The copy is generic.
4. **Clarification friction (not counted as failures):**
   - #8: a broad-region start is asked again although the prompt names the landmark.
     Using `understanding.mustVisitPlaces[0]` as the start candidate when the start is a
     broad region would remove that step.
   - #4 and #6: a single plausible candidate in the same locality, or a localized name
     such as "Munich" for "München", still triggers "Which … did you mean?". Comparing
     against localized names, and accepting a sole candidate whose locality matches,
     would remove those steps.
5. **GraphHopper free tier:** a `429` again surfaced as "temporarily busy" during a long
   loop search (#22). The paid Basic plan is already in the launch plan.

## Latency

| Measure | Session 4 | Session 3 |
| --- | --- | --- |
| End-to-end, successful plans (n = 9) | median **42 s**, range 27–71 s; 7 of 9 ≤ 60 s (#1 run 1 counted with its 24 s timeout) | median 46 s, 32–79 s; 6 of 8 ≤ 60 s |
| Planning call, successes | median 27 s (11–63 s) | median 29 s |
| Intent call, successes (n = 13) | median 12.2 s (5.2–19.1 s) | median 15.8 s |
| Intent timeouts | 1 of 14 (both hedged calls hung, 24 s) | 1 of 18 |
| Hedge sent / won | 9 of 14 sent (64 %), won 1 | 15 of 18 sent, won 3 |

The over-60 s cases come from slow model turns (#16 had one 26 s turn), not from routing.

## Cost

**Prices:** the same source and values as session 3, looked up on 2026-12-02 and not
fetched again:

- [aistudio.google.com/docs/pricing](https://aistudio.google.com/docs/pricing),
  `gemini-3.8-flash`, paid Standard tier:
  - USD 0.75 / 3.75 per 1M input / output tokens through 2026-12-31;
  - USD 1.50 / 7.50 from 2027-01-01.
- Grounding: 5,000 free queries per month, then USD 14 per 1,000.
- Exchange rate: 1 EUR = 1.0856 USD (ECB, 2026-12-02; the 2026-12-03 rate was not yet
  published at run time).

**Method:** the same as session 3.

- Every `provider_call_usage` event (Vercel `get_runtime_logs`, read-only, within minutes
  of each request) was summed per user prompt, including retries.
- Aborted calls are costed as fully billed, with the tokens of their winning sibling. An
  aborted current-information call is costed at 850 in / 500 out / 2 queries.
- Without that assumption, costs are 0–27 % lower.

| Prompt | Gemini calls (aborted) | Tokens in / out | Grounded queries | € now | € from 2027 |
| --- | --- | --- | --- | --- | --- |
| #15 ok (fewest calls) | 4 (0) | 28.2k / 1.0k | 2 | 0.023 | 0.046 |
| #6 ok | 6 (1) | 23.8k / 1.1k | 1 | 0.020 | 0.040 |
| #10 ok | 5 (1) | 35.3k / 1.2k | 2 | 0.028 | 0.057 |
| #1 run 1 ok (intent timeout + retry) | 9 (3) | 37.6k / 2.0k | 4 | 0.033 | 0.066 |
| #1 run 2 ok | 8 (1) | 39.3k / 1.6k | 3 | 0.033 | 0.065 |
| #4 ok | 7 (1) | 53.9k / 1.7k | 2 | 0.043 | 0.086 |
| #5 ok | 7 (0) | 65.0k / 1.4k | 3 | 0.050 | 0.100 |
| #8 ok | 7 (1) | 75.7k / 1.6k | 2 | 0.058 | 0.116 |
| #16 ok (two reviews) | 7 (1) | 90.6k / 1.4k | 2 | **0.067** | 0.135 |
| #13 failed | 6 (1) | 35.6k / 0.7k | 0 | 0.027 | 0.054 |
| #19 failed after 6 turns | 8 (1) | 161.3k / 0.8k | 0 | 0.114 | 0.229 |
| #18 failed, 2 plans | 10 (0) | 233.1k / 0.7k | 0 | 0.164 (0.08 per plan) | 0.327 |
| #22 busy + retry | 11 (0) | 220.1k / 1.7k | 2 | 0.158 (0.08 per plan) | 0.316 |

| Per plan | € now | € from 2027 |
| --- | --- | --- |
| Typical: median of the 9 successful plans | **0.033** | 0.066 |
| Mean of the 9 successful plans | 0.039 | 0.079 |
| Max measured, successful plan | 0.067 | 0.135 |
| Max measured, single planning attempt (#19, 6 turns at ~28k input) | 0.114 | 0.229 |

Failed plans are the expensive ones: 5–6 turns with 25–30k input each. A user retry pays
again.

### Per month at 30 plans per day

30 × 30 = 900 plans per month. Grounding uses 1–4 queries per plan, a median of 2, so
900–3,600 queries per month. That is inside the 5,000 free queries, so it costs €0.
GraphHopper Basic is €69 per month.

| Scenario | Gemini €/month | Grounding | GraphHopper | **Total €/month** | From 2027 |
| --- | --- | --- | --- | --- | --- |
| Typical (€0.033 per plan) | 30 | 0 | 69 | **99** | 128 |
| Mean of successes (€0.039) | 35 | 0 | 69 | **104** | 140 |
| Every plan at the measured single-attempt max (€0.114) | 103 | 0 | 69 | **172** | 275 |

Session 3's typical figure was €0.044 per plan (€108 per month). Session 4 is lower mainly
because most successful plans needed only 1–2 selection turns. Not included: Geoapify,
Overpass/Wikidata (free tiers) and Vercel Hobby.

## Next

- To reach 22, fix at least one of #13, #18, #19 or #22 without breaking a passing
  prompt. #22 is a product decision: map typed multi-day trips to the multi-day flow, or
  refuse them honestly. An honest refusal does not pass the current bar unless the prompt
  doc marks #22 as an expected refusal or clarification.
- An honest, specific out-and-back or one-way offer would turn #18 and #19 into useful
  answers, and #13 needs the hiking profile question settled.
- Re-confirm #5 (it routed once; sessions 1–3 ended in an intent timeout or a `422`) and the 60 s latency on #14 and #16.
- A device run on a German-language iPhone would settle whether #6's clarification is
  language-dependent.
