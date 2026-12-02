# Functional go/no-go results — V1, session 3 (2026-12-02) and combined verdict

Prompt list and bar: [FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
Earlier sessions: [2026-11-30](GO_NO_GO_RESULTS_V1_2026-11-30.md),
[2026-12-01](GO_NO_GO_RESULTS_V1_2026-12-01.md). Same owner approval, lane, request
replay and deviations as before: personal test lane, Nominatim instead of Apple's
geocoder, request-level replay with no UI run.

## Verdict

**NO-GO.** Using the latest result for each prompt across sessions 1–3:

| Result | Count | Prompts |
| --- | --- | --- |
| ok | 14 | 2, 3, 6, 7, 9, 10, 11, 12, 14, 15, 16, 17, 20, 21 |
| honest refusal / clarification | 4 | 22 ¹, 23, 25 (refusal); 24 (expected clarifying question) |
| error / wrong | 6 | 1, 5, 8, 13, 18, 19 |
| inconclusive | 1 | 4 (not run: disk) |

**18 of 25 pass**, or 17 if #22's clarifying question is not accepted. If #4 also
passes, the best case is 19. The bar is 22. All six failures happen in the planning
step; none is an intent timeout.

¹ #22 ("Mehrtägige Wanderung auf dem Rennsteig, 3 Tage") resolved to point-to-point
with only the region "Rennsteig" and no start or end. The app therefore asks
"Where should the route start?". That is a specific and honest question, but it is not
a multi-day plan. The verdict is the same either way.

What improved since session 2:

- **Intent timeouts are mostly gone.** 1 of 18 intent requests timed out, against about
  half in sessions 1–2. Every former intent-timeout prompt (1, 2, 5, 8, 11, 14, 24) now
  gets past intent. Four of them then failed in planning.
- **Faster.** The median end-to-end time of the 8 successes was 46 s, and 6 of 8 were
  under 60 s. In session 2 the times were 52–60 s; in session 1, 75–96 s.
- **Cheaper.** A successful plan made 4–9 Gemini calls and cost a median of **€0.044**
  at today's prices; see the cost section.
- **No invented geometry.** Every route came from GraphHopper. Each geometry length is
  within 1 % of the reported distance. Each loop starts and ends within 40 m of the
  resolved start.

## Run facts

- **Backend:** production `backend-zeta-amber-69.vercel.app` serves main `47533b4`
  (PR #78), deployment `dpl_GfTTKH9zkGbQpULCnGQFcLaHPZWB`, READY since 10:29 UTC. Checked
  read-only with Vercel `list_deployments` before the first request.
- **Requests:** 34 personal-lane requests between 15:56:12 and 16:12:48 UTC: 18
  `parse-intent` and 16 `llm-plan-route`, sequential, one at a time. No `429` from the
  lane.
- **Power:** the Mac was on AC power with `caffeinate -dimsu` running. Every request
  finished well inside its client timeout, and no request was lost to sleep.
- **Web research skipped, as expected:** every plan returned `webResearchStatus:
  "unavailable"` with "Web sources were not checked for this route". The server logged
  `interactive_web_research_disabled`. This is the PR #78 default, not a failure.
- **Retries:** a user-style retry was sent where the app says "try again": #8 after
  "busy" and #1 after "temporarily unavailable". The table shows both attempts; the
  verdict uses the final one. #9 was repeated by replaying the identical planning
  request, which reproduces session 1's repeat case.
- **Cost data:** `provider_call_usage` and `llm_first_planning_completed` events were
  read with Vercel `get_runtime_logs` (read-only) within minutes of each request.
- **#4 not run:** it needs a simulator build with Apple geocoding. `df -h /` showed
  3.1 GB free, below the 8 GB minimum, so no xcodebuild ran and nothing was deleted.

## Session 3 results

Time = intent + planning call, as returned to the client (geocoding excluded).
Distances are GraphHopper-measured.

| # | Prompt (short) | Result | Time | Distance vs request | Notes |
| --- | --- | --- | --- | --- | --- |
| 17 | Coastal walk from Lagos, ~2 h | ok | 8.2 + 34.3 = **42 s** | 7.1 / 8 km (−11 %) | Ponta da Piedade, Praia Dona Ana; 198 m ascent; max 2.6 km from start. "coastal walk" not checked against map data (stated) |
| 18 | Gravel ride around Lake Constance, 60 km | **wrong** | 17.7 + 22.2 = 40 s | — | `422` "could not start or finish close enough to the requested point". The geocoded start is in the lake (47.648, 9.347), and the nearest road snap is 1.5 km away (limit 150 m). Apple's geocoder may also return a lake point for "Lake Constance" |
| 19 | 20 km day hike in Yosemite Valley | **wrong** | 5.3 + 20.9 = 26 s | — | `422` "could not reach the requested stops". 5 planner turns; every candidate loop was rejected as `excessive_detour` / `waypoint_not_reached`. Backtracking ratio 0.67–0.99 against a loop limit of 0.45. A valley floor allows few true loops |
| 22 | Rennsteig, 3 days | clarification | 20.1 s | — | See ¹ above. Intent confidence 0.35, `targetDurationMinutes` 432 |
| 1 | 15 km Rundwanderung ab Lüneburg | **error** ×2 | 11.6 + 11.6 = 23 s; retry 8.6 + 11.4 = 20 s | — | `503 research_unavailable`, "Outdoor research is temporarily unavailable." The model's first `search_places` call failed strict argument validation (`search_schema`), and the whole plan was aborted. Reproduced on the retry |
| 2 | Rundwanderung um Wernigerode, ~3 h | ok | 19.8 + 23.3 = **43 s** | 10.3 / 12 km (−14 %) | 3 h → 12 km; GraphHopper estimates 2 h 41 min. Agnesberg, Armeleuteberg; 417 m ascent |
| 5 | 40 km Radtour ab Leipzig, flach | **wrong** | 16.9 + 31.0 = 48 s | — | `422` "did not provide an acceptable match". 5 planner turns; loops rejected for backtracking (0.71) and stops 108 m off the path (limit 100 m). Loop repair runs for foot loops only |
| 8 | Sächsische Schweiz, Basteibrücke | **wrong** | 1st: 13.4 + 28.5 = 42 s → `429` "busy". Retry: 24.2 (`504` intent timeout) + 24.0 + 24.9 = 73 s | 11.1 / 10 km (+11 %) | The 1st plan hit a GraphHopper `429` (free tier) mid-planning. The retry routed a loop around Papststein from the region centroid, 6–9 km from the Bastei. "Basteibrücke / Bastei: map data temporarily unavailable" (stated). The named landmark was not reached |
| 11 | Easy 5 km walk in Central Park | ok | 10.2 + 21.8 = **32 s** | 5.9 / 5 km (+17 %) | Great Hill, Summit Rock, Vista Rock (labelled "peak"); max 1.7 km from start |
| 14 | Half-day hike near Innsbruck with a hut | ok (partial) | 15.8 + 62.8 = **79 s** | 13.6 / 14 km (−3 %) | 3.5 h → 14 km; 466 m ascent; viewpoints above Innsbruck. Hut wish "not found in the map search" (stated), although the Innsbruck Nordkette slopes have several huts. Over 60 s: two planner turns took 17 s and 24 s |
| 24 | Wanderung | honest clarification | 14.3 s | — | Intent: hiking, no place → the app asks "Where should the route start?" (expected) |
| 13 | Zermatt → Riffelsee | **wrong** (again) | 18.6 + 21.6 = 40 s | — | `422` "found no connection between the requested points". GraphHopper `route_connection_not_found` on both attempts, including a direct leg to Riffelsee |
| 9 | 12 km loop from Keswick, lake views | ok ×2 | 22.7 + 33.8 = **56 s**; identical repeat 20.3 s | 11.5 / 12 km (−4 %); repeat 11.7 km (−3 %) | Friar's Crag, Ashness Bridge, Walla Crag / Surprise View. The repeat no longer returns session 1's `422`. Lake wish: "Tewet Tarn found, but not included", although the route runs along Derwentwater |
| 3 | Ilsenburg → Brocken (regression check) | ok | 22.3 + 21.0 = **43 s** | 17.6 km A→B (no target) + 20.2 km alternative | Via Ilsefälle and Obere Zeterklippe; 987 m ascent; ends 10 m from the summit point |
| 12 | 50 km road ride from Girona (regression check) | ok | 12.6 + 35.6 = **48 s** | 58.7 / 50 km (+17 %, stated) | Same Rocacorba loop as session 2 (2,603 points, 1,207 m) |

## Combined results (latest per prompt)

| # | Latest session | Result |
| --- | --- | --- |
| 1 | 3 | error (`503`, tool-argument validation) |
| 2 | 3 | ok |
| 3 | 3 | ok |
| 4 | — | inconclusive (not run: disk) |
| 5 | 3 | wrong (`422`, no acceptable bike loop) |
| 6 | 1 | ok |
| 7 | 1 | ok |
| 8 | 3 | wrong (landmark not reached; first try `429`) |
| 9 | 3 | ok (twice) |
| 10 | 1 | ok |
| 11 | 3 | ok |
| 12 | 3 | ok |
| 13 | 3 | wrong (`422`, no connection) |
| 14 | 3 | ok (partial; 79 s) |
| 15 | 2 | ok |
| 16 | 1 | ok |
| 17 | 3 | ok |
| 18 | 3 | wrong (`422`, start in the lake) |
| 19 | 3 | wrong (`422`, no acceptable loop) |
| 20 | 1 | ok |
| 21 | 1 | ok (partly; "tomorrow morning" dropped) |
| 22 | 3 | clarification (start missing) |
| 23 | 1 | honest refusal |
| 24 | 3 | honest clarification |
| 25 | 1 | honest refusal |

## Still failing — most likely causes

1. **A single bad tool call aborts the plan (#1, 2 of 2).** The model's
   `search_places` arguments fail strict validation in
   `backend/src/dynamicResearch/planner.js:812` (`search_schema`). The endpoint then
   maps `invalid_tool_arguments` to a generic `503 research_unavailable` in
   `backend/src/llmPlanning/llmFirstPlanningEndpoint.js:314`. Returning the validation
   error to the model for one repair turn would probably fix it. At minimum the message
   should not say "temporarily": the failure repeats for the same prompt.
2. **Loop acceptance rejects valid areas (#5, #19).** Candidate loops fail the loop
   backtracking limit of 0.45 (`backend/src/llmPlanning/backtrackingGeometry.js:90`) or
   the 100 m stop-approach limit (`backend/src/dynamicResearch/routing.js:204–208`).
   - Loop repair (`planner.js:1121`, `1141`) applies only to foot loops, so bike loops
     such as #5 get no repair.
   - Valleys such as Yosemite (#19) have few true loops. An honest out-and-back
     fallback, or a clear "no loop here" message, would serve these prompts.
3. **Region or lake anchors (#18, #8).** When the place is a lake or a region, the
   geocoder returns its centroid. The plan then starts in the water (#18) or kilometres
   from the named landmark (#8). The landmark lookup for "Basteibrücke" reported map
   data as unavailable. Re-check both with Apple geocoding; the anchoring in
   `BackendDynamicResearchPlanningClient` should prefer a named landmark or a
   shore/trailhead point.
4. **#13 Zermatt → Riffelsee: no GraphHopper connection.** It fails even on the direct
   leg and after snap recovery (`backend/src/routing/graphHopperProvider.js:124–130`).
   Hypothesis, not verified: hiking uses GraphHopper's `foot` profile, which excludes
   paths above SAC T1 (`sac_scale` ≥ mountain_hiking), and the Riffelsee trail is T2.
   Try the hosted `hike` profile for hiking.
5. **GraphHopper free tier rate-limits during a plan (#8, first try).** A GraphHopper
   `429` (`graphHopperProvider.js:321`) surfaces as "Outdoor-adventure planning is
   temporarily busy". The paid Basic plan is already part of the launch plan.

## Latency

| Measure | Session 3 | Session 2 | Session 1 |
| --- | --- | --- | --- |
| End-to-end, successful plans (n = 8) | median **46 s**, range 32–79 s; 6 of 8 ≤ 60 s | 52–60 s | 75–96 s |
| Planning call, successes | median 29 s (21–63 s) | 41–44 s | 61–84 s |
| Intent call, successes (n = 17) | median 15.8 s (5.3–24.0 s) | 4.8–16.4 s | 7.4–15.1 s |
| Intent timeouts | 1 of 18 (both hedged calls hung) | 3 of 6 | 16 of 29 |

- The intent step is now the slow half for short plans. About 3,000 tokens in and 260
  out still take 10–24 s, which points to provider latency, not prompt size.
- The planner phases with the most time per plan: place search 0.2–20 s (Geoapify/OSM)
  and current information 8–14 s. When current information hits its 14 s cap, the call
  is aborted (#2, #3).

### Intent hedge

| Measure | Value |
| --- | --- |
| Intent requests | 18 |
| Hedge sent (primary still pending after 10 s) | 15 of 18 (**83 %**) |
| Hedge won | 3 of 15 sent (**20 %**; #18, #2, #5) |
| Primary won after a hedge was sent | 11 |
| Both calls hung until the 24 s deadline | 1 (#8 retry, first attempt) |
| Early retry (`early_retry`) | 0 |

The hedge removed the timeouts. It costs a second intent call on 83 % of requests,
because the primary usually takes longer than 10 s even when it succeeds.

## Cost per plan (measured)

**Prices** (looked up 2026-12-02, excluding VAT; source
[aistudio.google.com/docs/pricing](https://aistudio.google.com/docs/pricing), redirected
from ai.google.dev/gemini-api/docs/pricing):

- `gemini-3.8-flash`, paid tier, Standard:
  - USD 0.75 per 1M input tokens and USD 3.75 per 1M output tokens (thinking billed as
    output) through 2026-12-31;
  - USD 1.50 / 7.50 from 2027-01-01.
- Grounding with Google Search: 5,000 free search queries per month (shared across
  Gemini 3+), then USD 14 per 1,000 queries, billed per query. Daily cap of 1,500.
- Exchange rate: 1 EUR = 1.0856 USD (ECB reference rate, 2026-12-02).
- The model id is assumed to be the default `gemini-3.8-flash`. The logs report
  `thinkingMode: "low"`; the env value itself was not read.

**Method:** every Gemini call's `provider_call_usage` event was summed per plan. Aborted
calls report no token counts.

- The page says nothing about billing for cancelled requests. Each aborted call is
  therefore costed as if fully billed, with the same tokens as its winning sibling, or
  850 in / 500 out / 2 queries for an aborted current-information call.
- Without that assumption, the costs below are 0–17 % lower.

**Calls per plan** (intent + planning):

- Intent: 1–4 calls; 2 in most cases, because of the hedge.
- Planning: 1–5 selection turns, 0–1 quality reviews and 0–1 current-information calls
  with 2 grounded search queries.
- No web-research calls.
- Inputs grow with each turn, to 30k tokens. Outputs are small (20–600 tokens) and
  thinking is almost zero (451 and 276 tokens, once each).

| Plan | Gemini calls (aborted) | Tokens in / out | Grounded queries | € now | € from 2027 |
| --- | --- | --- | --- | --- | --- |
| #17 ok (fewest calls) | 4 (0) | 13.0k / 1.5k | 2 | 0.014 | 0.028 |
| #11 ok | 7 (1) | 41.9k / 1.3k | 2 | 0.033 | 0.067 |
| #9 ok | 6 (1) | 69.3k / 1.3k | 2 | 0.052 | 0.105 |
| #12 ok | 6 (1) | 79.3k / 1.0k | 2 | 0.058 | 0.116 |
| #14 ok | 7 (1) | 89.6k / 1.5k | 2 | 0.067 | 0.134 |
| #8 retry ok (intent timeout + retry) | 9 (3) | 122.0k / 2.0k | 2 | **0.091** | 0.183 |
| #19 failed after 5 turns | 6 (0) | 120.5k / 0.6k | 0 | 0.085 | 0.169 |
| #22 / #24 clarification (intent only) | 2 (1) | 6.0k / 0.5k | 0 | 0.006 | 0.011 |

| Per plan | € now | € from 2027 |
| --- | --- | --- |
| Typical: median of the 8 successful plans | **0.044** | 0.087 |
| Mean of the 8 successful plans | 0.048 | 0.096 |
| Max measured | 0.091 | 0.183 |
| Theoretical ceiling: all `DYNAMIC_LIMITS` used (≈ 16 generations at ~30k input, intent retried) | ≈ 0.37 | ≈ 0.75 |

Failed plans are not free; they cost €0.005–0.085 each. A user retry pays again.

### Per month at 30 plans per day

30 plans × 30 days = 900 plans per month. Grounding needs about 1,800 queries per month
(2 per plan), inside the 5,000 free queries, so it costs €0. GraphHopper Basic is
€69 per month (5,000 credits/day; a plan uses about 2–10).

| Scenario | Gemini €/month | Grounding | GraphHopper | **Total €/month** | From 2027 |
| --- | --- | --- | --- | --- | --- |
| Typical (€0.044 per plan) | 39 | 0 | 69 | **108** | 147 |
| Every plan at the measured max (€0.091) | 82 | 0 | 69 | **151** | 233 |
| Every plan at the theoretical ceiling (€0.37) | 337 | 0 ² | 69 | **406** | 743 |

² The ceiling allows up to 3 current-information calls (6 queries), which is
5,400 queries per month and slightly over the free 5,000. The extra 400 queries cost
about €5.

Not included: Geoapify and Overpass/Wikidata (free tiers in use) and Vercel Hobby.
The measured typical cost is about a third of session 2's estimate of €0.13. The main
reasons are that no web-research call is made and that thinking tokens are near zero.

## Remaining

- Fix the five failure causes above, then re-run 1, 5, 8, 13, 18 and 19.
- Run #4 on the simulator with Apple geocoding once at least 8 GB of disk is free.
  Re-check #8, #13 and #18 there too, because their anchors depend on the geocoder.
- Next lane day: about 35 requests are needed for those re-runs, plus 2–3
  regression checks.
