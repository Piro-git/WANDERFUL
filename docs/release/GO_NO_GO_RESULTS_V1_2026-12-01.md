# Functional go/no-go results — V1, session 2 (2026-12-01) and combined verdict

Prompt list and bar: [FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
Session 1: [GO_NO_GO_RESULTS_V1_2026-11-30.md](GO_NO_GO_RESULTS_V1_2026-11-30.md).
Same owner approval, lane, request replay and deviations as session 1 (Nominatim
stand-in for Apple geocoding, no UI run).

## Combined verdict (sessions 1 + 2)

**NO-GO, partial.** 20 of 25 prompts have a conclusive result; 5 are inconclusive.

| Result | Count | Prompts |
| --- | --- | --- |
| ok | 10 | 3, 6, 7, 9, 10, 12, 15, 16, 20, 21 |
| honest refusal | 2 | 23, 25 |
| error / wrong | 8 | 1, 2, 5, 8, 11, 14, 24 (intent timeout); 13 (no route for a well-known trail) |
| inconclusive | 5 | 4 (test geocoder); 17, 18, 19, 22 (requests lost to Mac sleep, see below) |

The bar is ≥ 22 of 25 ok or honest refusal. Even if all 5 inconclusive prompts pass,
the best possible score is 17 of 25. Seven of the 8 errors are intent timeouts from
session 1 that were not re-run after PR #73, plus #14, which timed out again today.

- **Geometry:** no invented or far-away geometry in either session. Both new routes come
  from GraphHopper (783 and 2,603 points). Each geometry length is within 1.5 % of the
  reported distance. Each route starts and ends within 30 m of the resolved start.
- **Errors:** no crash or generic error. Each failure was a typed `504 intent_timed_out`
  after 24–25 s, which the app shows as "try again".
- **Latency:** the two plans completed today took 52 s and 60 s end to end, at the
  ~60 s bar. In session 1 every success took 75–96 s.

## Session 2 run facts

- **Backend:** production `backend-zeta-amber-69.vercel.app`, checked read-only with
  Vercel `list_deployments`.
  - Production serves `cce1899` (PR #76), created at 07:45:22 UTC. The first request
    went out at 07:45:58 UTC.
  - PRs #75 and #76 change nothing under `backend/` (`git diff 2758af4 cce1899 -- backend`
    is empty). So whichever deployment answered, every request ran the backend of
    PR #73 + PR #77.
- **Lane budget:** 15 personal-lane requests were sent today, between 07:45 and
  10:32 UTC: 11 `parse-intent` and 4 `llm-plan-route`. The cap is ~40 per instance-day
  and was not reached; no 429.
- **Mac sleep:** the Mac went into deep idle sleep on battery during the run.
  - Eight requests (#17 ×2, #18 plan ×2, #19 ×2, #22 retry) "lasted" 148–1,051 s on the
    client. Those times are far past the script's own 100 s and 175 s abort timers,
    which only fits a suspended process.
  - What the server did with those requests is unknown. The Hobby plan keeps runtime
    logs for 1 hour, and they had expired by the time of this write-up (16:20 UTC).
  - These prompts are recorded as **inconclusive**, not as backend failures.
- **This write-up session:** the Mac was **on battery** (`pmset -g batt`: "Battery
  Power", 70 %), so no new requests were sent.

## Session 2 results

Time = successful intent + planning call. Distances are GraphHopper-measured.

| # | Prompt (short) | Result | Time | Distance vs request | Geometry / notes |
| --- | --- | --- | --- | --- | --- |
| 12 | 50 km road ride from Girona | ok | 11.7 + 40.7 = **52 s** | 58.7 / 50 km (+17 %, stated in the explanation) | Loop of 2,603 points, 1,207 m ascent. Start and end 30 m from Girona; max 16.8 km from start (north-west, via Rocacorba). Quality "complete". No alternative |
| 14 | Half-day hike near Innsbruck with a hut | **error** | 24.3 s + 24.3 s | — | `504 intent_timed_out` (deadline 24,000 ms) on both the first attempt and the user-style retry |
| 15 | 10 km loop from Katoomba | ok | 16.4 + 44.0 = **60 s** | 12.4 / 10 km (+24 %) plus an 8.4 km alternative (−16 %) | 783 points, 561 m ascent. Max 2.7 km from Katoomba. Katoomba Falls Lookout, Olympian Rock, Meehni |
| 17 | Coastal walk from Lagos, ~2 h | inconclusive | — | — | Intent call lost to Mac sleep twice (148 s, 277 s on the client) |
| 18 | Gravel ride around Lake Constance, 60 km | inconclusive | intent 4.8 s | — | Intent correct (gravel, loop, 60 km, lake wish). Planning call lost to Mac sleep twice (912 s, 1,051 s). The stand-in geocoder put the anchor in the middle of the lake (47.648, 9.347); check with Apple geocoding |
| 19 | 20 km day hike in Yosemite Valley | inconclusive | — | — | Intent call lost to Mac sleep twice (906 s, 1,019 s) |
| 22 | Rennsteig, 3 days | inconclusive (1 real timeout) | 25.0 s | — | First attempt `504 intent_timed_out`; the retry was lost to Mac sleep (182 s) |

## New behaviour after PRs #73 / #77

- **Planning is faster:** 41 s and 44 s for the planning call, against 61–84 s in
  session 1. End to end the median success went from 83.5 s to 56 s and the maximum
  from 96 s to 60 s. Only two samples today, so treat this as indicative.
- **Intent failures did not drop:** 3 of the 6 `parse-intent` calls the server answered
  timed out at the new 24 s deadline (session 1: 16 of 29 at 15 s). The
  successful calls took 4.8–16.4 s. The longer deadline plus one early retry has not
  fixed the failure mode; requests either finish within ~17 s or hang.
- **Web research fell back in both plans:** both plans returned
  `webResearchStatus: "unavailable"` with "Web sources could not be verified. This route
  is based on map data and GraphHopper routing."
  - The grounded research call did not finish inside the overlapped phase budget, so
    the planner continued on map data only.
  - The routes are fine, but the AI-research part of V1 effectively did not show up.
- **Not exercised today:** "tomorrow morning" → 09:00 (#21) and the Everest caution
  (#23), because those prompts were not re-run.

## Top remaining problems

1. **Intent timeouts.** Roughly half of the intent calls time out, at 15 s and at 24 s
   alike: `POST /api/parse-intent` → `backend/src/parseIntent.js`
   (`parseWithGoogle`, `thinking_level: 'low'` only for the exact default model id).
   - The deadline is `INTENT_PROVIDER_TIMEOUT_MS` in
     `backend/src/operations/productionConfiguration.js`; the personal-lane copy is in
     `backend/src/personalTest/personalTestService.js`.
   - The bimodal timing points to provider-side hangs, not slow-but-finishing calls.
     Next steps: log time-to-first-byte per attempt; a hedged second request at ~10 s
     instead of a retry after the deadline; check the deployed `GOOGLE_MODEL` value.
2. **Grounded web research never lands.** See `backend/src/dynamicResearch/planner.js`
   (`loadInitialResearch` and `initialWebFailure`, about lines 612–627),
   `generateContentWebResearch.js` (60 s call deadline) and the web phase maximum in the
   planning-time configuration.
   - Either give the web phase enough time or stop paying for a call whose result is
     discarded: grounding queries and tokens are billed either way.
3. **#13 Zermatt → Riffelsee "no connection"** (session 1) and **#9's repeat-request
   `422`** are unconfirmed; neither was re-run.
4. **"Around a lake" prompts** (#18) can anchor in the water when the geocoder returns
   the lake centroid; check how `BackendDynamicResearchPlanningClient` anchors region
   prompts.

## Cost per plan

**No measured token counts exist for these runs.** The backend reduces each Interactions
call to input/output/thought counters
(`backend/src/llmPlanning/adapters/interactionMetrics.js`), but no response carries
them. Runtime logs are kept for 1 hour on Hobby and had expired. Call counts below are
measured from the responses' `counts`; **token volumes are estimates**, sized from the
request shapes in `backend/src/dynamicResearch/`.

**Measured per successful plan** (#12, #15):

- Intent: 1 Gemini call.
- Planning: 6–7 Gemini generations: 3–4 planner turns, 1 web-research call with Google
  Search grounding, 1 current-information call and 1 quality review.
- 2 map-place searches (Geoapify/OSM, not Gemini).
- 3 access checks.
- 2–4 GraphHopper route calls.

The hard ceilings in `DYNAMIC_LIMITS` are 16 generations, 2 quality reviews, 3
current-information generations and 5 routes. A failed intent call still costs up to
24 s of Gemini work.

**Prices** (looked up 2026-12-01, excluding VAT):

- `gemini-3.8-flash`, paid tier, Standard:
  - until 2026-12-31: USD 0.75 per 1M input tokens and USD 3.75 per 1M output tokens
    (output includes thinking);
  - from 2027-01-01: USD 1.50 / 7.50.
- Grounding with Google Search: 5,000 search queries per month free (shared across
  Gemini 3.x), then USD 14 per 1,000 queries, billed per search query. Daily cap of
  1,500 grounded requests.
- Sources: [Gemini API pricing](https://ai.google.dev/gemini-api/docs/pricing) (now
  served from aistudio.google.com/docs/pricing). The pricing tables on
  [Vertex AI pricing](https://cloud.google.com/vertex-ai/generative-ai/pricing) differ;
  the Gemini API figures are used here.
- GraphHopper ([pricing](https://www.graphhopper.com/pricing/), [what is one
  credit](https://support.graphhopper.com/support/solutions/articles/44000718211-what-is-one-credit-)):
  - The Free plan has 500 credits per day and is non-commercial only.
  - Basic: €69 per month for 5,000 credits per day. Standard: €199 for 15,000.
    Premium: €479 for 50,000.
  - A route with 2–10 points costs 1 credit; `alternative_route` costs 2;
    `round_trip` costs 2.
  - Third-party listings show €56/160/384 for the same plans. The official page shows
    €69/199/479, which are used here.
- Exchange rate: 1 EUR = 1.1172 USD (ECB reference rate, 2026-11-30).

**Per-plan scenarios** (euros, one plan = intent + planning call):

| Scenario | Tokens in / out (incl. thinking) | Grounded queries | GraphHopper credits | Gemini tokens € now (2027) | Grounding € (after free tier) | **Total € now** (2027) |
| --- | --- | --- | --- | --- | --- | --- |
| min (#15-like: 6 generations, 2 routes) | 35 k / 9 k | 2 | 2 | 0.054 (0.107) | 0.025 | **0.08** (0.13) |
| median (#12-like: 7 generations, 4 routes) | 68 k / 14 k | 3 | 5 | 0.093 (0.185) | 0.038 | **0.13** (0.22) |
| max (all ceilings, intent retried) | 368 k / 55 k | 5 | 10 | 0.432 (0.863) | 0.063 | **0.49** (0.93) |

GraphHopper is a fixed monthly fee, not a per-plan charge; it is included in the table
below.

**Daily / monthly cost** at today's Gemini prices; 30-day month; GraphHopper plan
included:

| Plans per day | min €/day · €/month | median €/day · €/month | max €/day · €/month | GraphHopper plan needed |
| --- | --- | --- | --- | --- |
| 50 | 5 · 150 | 7 · 208 | 25 · 748 | Basic €69 (100–500 credits/day; the Free plan is non-commercial) |
| 200 | 16 · 479 | 26 · 788 | 99 · 2,972 | Basic €69 (400–2,000 credits/day) |
| 1,000 | 73 · 2,182 ¹ | 112 · 3,350 ¹ | 455 · 13,650 ¹ | Basic €69 to Standard €199 (2,000–10,000 credits/day; Basic allows 1 request/s) |

¹ The grounding daily cap of 1,500 queries is reached at about 500 plans per day.
Grounding cost is therefore capped, and the remaining plans would run without web
research.

From 2027-01-01 the Gemini token part doubles, which puts the median at about
€0.22 per plan. At 50, 200 and 1,000 plans per day that is roughly €350, €1,340 and
€6,100 per month.

Measure real tokens on the next run: read `get_runtime_logs` within 1 hour of each
request, or add a log drain. That would replace these estimates.

## Remaining for a third session

Needs the Mac **on AC power**, with `caffeinate -dimsu` around the runner. The lane
cap resets 24 h after the instance's first request; the first request today was
07:45:58 UTC.

| Group | Prompts | Lane requests |
| --- | --- | --- |
| Re-run (lost to sleep) | 17, 18, 19, 22 | ~8 |
| Re-check intent timeouts | 1, 2, 5, 8, 11, 14, 24 | ~14, plus retries |
| Re-checks | #13 Zermatt → Riffelsee; #9 Keswick twice | ~5 |
| Simulator with Apple geocoding | #4 | — |

That is about 27–35 lane requests, so plan for a fresh lane day.
