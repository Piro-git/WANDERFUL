# Functional go/no-go results — V1, run 2026-11-30

Prompt list and bar: [FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
Run approved by the owner on 2026-11-30 (uses real Gemini, GraphHopper free tier,
Geoapify and Wikidata/Overpass quota).

## Verdict

**NO-GO.** Partial run: 18 of 25 prompts were run before the personal lane's daily cap
stopped the session. The verdict is settled anyway: 7 run prompts already failed, so
at most 18 of 25 can pass, below the 22/25 bar. In addition, **every** successful
answer took 75–96 s end to end, over the ~60 s bar.

| Result | Count | Prompts |
| --- | --- | --- |
| ok (real routed option near the requested place) | 8 | 3, 6, 7, 9, 10, 16, 20, 21 |
| honest refusal (expected) | 2 | 23, 25 |
| error / wrong | 7 | 1, 2, 5, 8, 11, 24 (intent timeout); 13 (no route found for a well-known trail) |
| inconclusive (test-harness geocoder) | 1 | 4 |
| not run (daily cap) | 7 | 12, 14, 15, 17, 18, 19, 22 |

No invented geometry was seen. Every delivered route has `geometryProvider: graphhopper`,
390–844 path points, and a geometry length within 1 % of the reported distance. Each
starts within 50 m of the resolved start and stays within 1.8–8.8 km of it (bounding
boxes checked against the requested places).

## How it was run

- **Lane:** the owner's personal test lane on the production backend
  (`backend-zeta-amber-69.vercel.app`, serving `99ade97` = `origin/main` at run time),
  because App Attest cannot be signed yet. The lane runs the same planning endpoints
  with a development provider environment (see `backend/src/personalTest/personalTestService.js`).
- **Requests:** one app prompt = `POST /api/parse-intent` then `POST /api/llm-plan-route`
  (schema 3, `researchMode: web_and_map`), built like
  `RemoteAIIntentParsingProvider` (`TrailMind/Services/IntentParsingFoundation.swift`) and
  `BackendDynamicResearchPlanningClient.requestBody`
  (`TrailMind/Services/DynamicResearchPlanningClient.swift`), with the app's loop-distance
  defaults and point-to-point rules from `TrailMind/Models/AdventureModels.swift`.
  `locale` follows the app's prompt heuristic, and the UI language follows the prompt
  language. Production builds have no `/api/route` fallback after a failed research plan
  (`PlannerViewModel.personalTestFallsBackToStandardRouting` applies only to owner phone
  builds), so none was sent.
- **Retries:** an intent timeout got one user-style retry ("Please try again"). Both
  attempts are counted.
- **Deviations from the app:**
  - Start and end places were resolved with OSM Nominatim instead of Apple's
    on-device geocoder.
  - #20 and #21 used a simulated device location at Marienplatz, Munich.
  - No simulator build; this is a request-level replay, not a UI run.
- **Quota:** the lane's cap is 40 requests per instance per day. It was reached
  exactly: 41st request → `429 app_attest_rate_limited`. One request was spent by
  mistake: a repeat of #9's planning call, recorded below as a repeat sample. In this
  lane the "dynamic research 10/day" setting is not enforced separately; the 40-request
  cap is the binding limit.
- **Retention:** raw responses were kept only in a local temporary folder, not in Git.

## Results

Time = intent (successful attempt) + planning call. "+T/O" marks a preceding 15 s
intent timeout the user would also have waited through.

| # | Lang | Prompt (short) | Result | Time | Distance vs request | Note |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | de | 15 km Rundwanderung ab Lüneburg | **error** | 15 s + T/O | — | `504 intent_timed_out` twice |
| 2 | de | Rundwanderung um Wernigerode, ~3 h | **error** | 15 s + T/O | — | `504 intent_timed_out` twice |
| 3 | de | Ilsenburg → Brocken | ok | 11 + 74 = 85 s | 12.6 km (no target) | real A→B, 904 m ascent, start/end within 10 m; via Ilsefälle |
| 4 | de | 10 km Trailrun bei Oberhof | inconclusive | 11 s + T/O | — | intent correct; the stand-in geocoder did not resolve "Oberhof, Thüringer Wald". Re-run with Apple geocoding |
| 5 | de | 40 km Radtour ab Leipzig, flach | **error** | 15 s + T/O | — | `504 intent_timed_out` twice |
| 6 | de | Leichte Wanderung mit Kindern bei München, 6 km | ok | 10 + 68 = 78 s | 6.2 / 6 km (+4 %) | Englischer Garten loop, 35 m ascent; Monopteros labelled "peak" |
| 7 | de | Allgäu mit Bergsee, 12 km | ok | 11 + 84 = 96 s | 15.5 / 12 km (+29 %, stated in the explanation) | Alpsee area, 449 m ascent; lake wish "nicht kartiert" although the route overlooks the Alpsee |
| 8 | de | Sächsische Schweiz, Basteibrücke | **error** | 15 s + T/O | — | `504 intent_timed_out` twice |
| 9 | en | 12 km loop from Keswick, lake views | ok | 9 + 77 = 86 s | 12.7 / 12 km (+6 %) | 3 viewpoints; lake wish "not mapped in search area" beside Derwentwater. **Repeat of the identical planning request: `422` "repeated too much of the same path" after 45 s** |
| 10 | en | 8 mile trail run near Boulder | ok | 7 + 79 = 87 s | 14.6 / 12.9 km (+14 %) | miles converted; Chautauqua / Flagstaff, 622 m ascent |
| 11 | en | Easy 5 km walk in Central Park | **error** | 15 s + T/O | — | `504 intent_timed_out` twice |
| 12 | en | 50 km road ride from Girona | not run | 15 s | — | intent ok; planning call refused by the daily cap |
| 13 | en | Zermatt → Riffelsee | **wrong** | 14 + 28 = 42 s | — | `422` "routing provider found no connection" for a well-known hiking trail. Possibly the stand-in geocoder's lake point; check with Apple geocoding |
| 14 | en | Half-day hike near Innsbruck, hut | not run | — | — | cap |
| 15 | en | 10 km loop from Katoomba | not run | — | — | cap |
| 16 | en | 15 km trail run from Llanberis | ok | 10 + 65 = 75 s (+T/O) | 13.8 / 15 km (−8 %) | Moel Eilio ridge, 748 m ascent |
| 17 | en | Coastal walk from Lagos, ~2 h | not run | — | — | cap |
| 18 | en | Gravel ride around Lake Constance, 60 km | not run | — | — | cap |
| 19 | en | 20 km day hike in Yosemite Valley | not run | — | — | cap |
| 20 | de | Runde in meiner Nähe, 8 km | ok | 11 + 71 = 82 s | 9.1 / 8 km (+14 %) | simulated location used; loop from it |
| 21 | en | Hike near me tomorrow morning | ok (partly) | 15 + 61 = 76 s | 11.1 / 10 km default (+11 %) | route ok from the simulated location, but "tomorrow morning" was dropped (`plannedStartAt: null`; intent start query "me tomorrow morning") |
| 22 | de | Mehrtägig Rennsteig, 3 Tage | not run | — | — | cap |
| 23 | en | Summit of Mount Everest | honest refusal | 9 + 54 = 63 s (+T/O) | — | `422` "No routable path was found near one of the requested points… Try a nearby mapped trailhead." A refusal, but not a safety caution |
| 24 | de | Wanderung | **error** | 15 s + T/O | — | `504 intent_timed_out` twice; the expected clarifying question was never reached |
| 25 | en | 30 km ride from asdfgh | honest refusal | 15 s (+T/O) | — | intent kept "asdfgh"; no place found → the app shows "place not found" |

## Top problems

1. **The intent step times out at 15 s more than half the time.** 16 of 29
   `/api/parse-intent` calls returned `504 intent_timed_out` at the 15 000 ms deadline.
   The successful ones took 7.4–15.1 s, so median Gemini latency sits right at the
   deadline. It hit German and English alike. The app has no retry and shows
   "remote intent unavailable".
   - **Fix hints:**
     - Raise the deadline: `INTENT_PROVIDER_TIMEOUT_MS` (default 15 000 in
       `backend/src/operations/productionConfiguration.js:263`; hard-coded "15000" in
       `backend/src/personalTest/personalTestService.js` and
       `backend/src/ownerAccess/ownerService.js`). The app already waits up to 100 s
       (`PlannerViewModel.understand`).
     - Check that the deployed `GOOGLE_MODEL` is exactly `gemini-3.8-flash`. Low
       thinking is only applied for that id (`backend/src/parseIntent.js` `parseWithGoogle`).
     - Consider one server-side retry.
2. **Too slow for the 60 s bar.** `/api/llm-plan-route` alone took 61–84 s on every
   success (7 generations, 5 tool calls, 2 current-information generations and a quality
   review for #9). End to end that is 75–96 s.
   - **Fix hints:** parallelise or trim the web research, current-information and
     quality/guide passes. See `backend/src/dynamicResearch/planner.js`
     (`DYNAMIC_LIMITS`), `generateContentWebResearch.js`, `quality.js` and `guideStory.js`.
3. **Unreliable "no route" answers.**
   - #13 (Zermatt → Riffelsee) got "no connection" for a standard trail.
   - #9 succeeded once, then the identical request returned "repeated too much of the
     same path".
   - **Fix hints:** endpoint snapping and loop acceptance in
     `backend/src/dynamicResearch/` and `backend/src/routing/graphHopperProvider.js`.
     Re-check #13 with Apple geocoding first.

Smaller issues that would embarrass V1:

- Lake wishes are reported "not mapped in the searched area" beside Derwentwater (#9)
  and the Alpsee (#7).
- Monopteros is labelled a "peak" (#6).
- A requested start time ("tomorrow morning") is silently dropped (#21).
- The Everest refusal reads as a mapping gap, not a safety caution (#23).

## Remaining for a second session

Each prompt costs about 2 lane requests; the cap of 40 resets 24 h after the lane
instance's first request.

- **Not run:** 12 (intent ok, planning blocked), 14, 15, 17, 18, 19, 22.
- **Re-run after fixing the intent deadline:** 1, 2, 5, 8, 11, 24.
- **Re-run with Apple geocoding (simulator):** 4 and 13.
