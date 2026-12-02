# Go/no-go route fixes

- Branch `codex/go-no-go-route-fixes`, based on `origin/main` at `47533b4`.
- [Draft PR #79](https://github.com/Piro-git/WANDERFUL/pull/79) includes the offline review fixes. Live acceptance remains open.
- Goal is to address the backend failures from the [18/25 go/no-go run](https://github.com/Piro-git/WANDERFUL/pull/71) against the [22/25 launch bar](../release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).

## Outcomes and cost

| Prompts | Evidence and result | Marginal cost |
| --- | --- | --- |
| #1 · Lüneburg | [Baseline planner](https://github.com/Piro-git/WANDERFUL/blob/47533b4/backend/src/dynamicResearch/planner.js#L812) threw on one invalid `search_places` argument object. The [endpoint](https://github.com/Piro-git/WANDERFUL/blob/47533b4/backend/src/llmPlanning/llmFirstPlanningEndpoint.js#L314) turned it into a generic 503. The [planner](../../backend/src/dynamicResearch/planner.js) now returns a structured error for a known, addressable tool call and permits one repair turn per plan. It retains the original call and thought signature, keeps validation strict, and gives a localized retry message if the arguments fail again. | At most one extra selection turn in a plan that encounters invalid arguments, within the existing generation, selection, tool-call and time budgets. The bad call spends no map or routing lookup. Using the run’s historical prices, an illustrative late turn with 30k input and 600 billed output tokens costs about €0.023, against the measured €0.044 typical whole plan. |
| #5 · Leipzig | [Baseline planner](https://github.com/Piro-git/WANDERFUL/blob/47533b4/backend/src/dynamicResearch/planner.js#L99) restricted planner-level circuit repair to foot loops. The [circuit router](../../backend/src/dynamicResearch/circuitRouting.js) now tries circular reordering or a GraphHopper `bike` round trip at the requested distance after a rejected retracing ride. The stop-free option requires client support and no named, wished-for or required stops. When a stop misses the 100 m gate, the planner can reuse sourced alternatives for a new circuit. A required stop remains mandatory. | No added model turn for application-selected repair. Rejected retracing can use up to two spare routing attempts inside the existing circuit and request budgets. The sourced replacement fixture uses two routing calls total and avoids a model revision turn. |
| #19 · Yosemite Valley | The [backtracking metric](../../backend/src/llmPlanning/backtrackingGeometry.js) checks reverse overlap on both great-circle arcs and GeoJSON segments using a 2 cm numerical tolerance. The 15.17 km asymmetric bike retrace and the Yosemite shared-stem and out-and-back fixtures stay rejected. Paths 5.6 m apart remain distinct, including the Yosemite and bike controls. The 0.45 loop backtracking and 100 m stop-approach limits still apply. Shape failures suggest a different trailhead, distance or one-way route. | No added model or routing budget. |
| #8 and #18 · Bastei and Lake Constance | [PlannerViewModel](../../TrailMind/ViewModels/PlannerViewModel.swift) resolves the typed start on iOS via [NativeGeocodingService](../../TrailMind/Services/GeocodingService.swift) and `MKLocalSearch`. [The client](../../TrailMind/Services/DynamicResearchPlanningClient.swift) sends schema 3 with numeric `anchor` and optional endpoint coordinates. [The backend contract](../../backend/src/dynamicResearch/contract.js) receives those coordinates without anchor type or geocoding the name. The Nominatim replay bypassed [iOS location policy](../../TrailMind/Services/LocationResolution.swift), which already asks for a concrete start when intent produces the Saxon Switzerland alias. A water-body result can still be classified as a landmark or settlement, depending on Apple's metadata. Prefer a named landmark or ask for a mapped shore access point on iOS if reproduced. | Investigation only. No added provider calls. |
| #13 · Zermatt to Riffelsee | [The dynamic router](../../backend/src/dynamicResearch/routing.js) sends `foot` for hiking, and [request validation](../../backend/src/routing/routeValidation.js) accepts `foot` and `bike`. `hike_rating` is a path detail. The [prior account bench](global-engine-bench.md#observed-mountain-routing-limits-2026-11-21) recorded hosted `hike` being rejected and the offered profiles as `car`, `bike` and `foot`. The T2 bench observations are consistent with a profile limitation. Riffelsee's specific failure and any paid plan's profile entitlement remain unverified. Keep `foot` until a supported plan and identical-endpoint comparison establish a safe option. | Investigation only. No added provider calls. |

## Review follow-up

- Required IDs are deduplicated and registered before itinerary validation. The repair must include the same mapped stop even if it omits the required list. Unrecoverable IDs stop the request, including when quality review is unavailable.
- A transient provider failure on an optional circuit retry preserves the earlier measured loop rejection. The provider code is recorded in private attempt diagnostics.
- The EN and DE loop copy offers one-way routing. The malformed-tool message suggests a shorter request with the intended distance. The planner uses loop-specific copy for measured shape failures and preserves the existing outcomes for required stops, review capacity, hard limits and unfinished model turns.
- Named-place repair describes `required` as optional. A batch of malformed sibling calls shares one repair opportunity. Reusing the rejected call ID returns the localized tool-argument error.
- Schema 3 permits at most 16 budgeted Gemini HTTP calls per plan, or 17 with optional guide narration enabled. The repair uses an existing selection slot. The five route reservations permit up to 10 GraphHopper HTTP calls for biking, allowing one snap recovery per reservation. Foot planning can use one additional standard-mode fallback during the request, for up to 11. These requests start with a resolved coordinate.

## Offline checks

| Check on Node 22.22.3 | `origin/main` at `47533b4` | Task branch |
| --- | --- | --- |
| `npm ci --ignore-scripts` | Pass | Pass |
| `npm run build` | Pass | Pass |
| `npm test` | 2,492 passed, 0 failed, 18 skipped | 2,519 passed, 0 failed, 18 skipped |
| `node --test backend/quality-gates/routeAcceptance.test.js` | 10/10 | 10/10 |
| `node backend/scripts/configure-research-app.js --check` | Pass | Pass |

A disposable loopback-only PostgreSQL 17.10 cluster ran all 11 opt-in suites on both revisions. The full runs encountered the same existing call-count assertion failures and route-correction predecessor-guard failures. Scratch runs restricted to the two changed malformed-tool scenarios exercised all 22 branch cases. Each made two selection calls, five Gemini calls across the acceptance harness, and one geocode. The continuation grant exhausted its lookup allowance on the second turn and correctly reported `research_budget_exhausted`.

## Next live go/no-go

With separate approval, rerun #1, #5 and #19 and record result, selection turns, GraphHopper calls and latency. Confirm #1 can complete after a corrected lookup, #5 returns a real low-climb circuit or a specific refusal, and #19 only earns a loop pass for acceptable geometry. On the iOS app, rerun #8 and #18 and log whether Apple resolves a concrete start or the app asks the user. Confirm any Bastei result reaches the named landmark or explicitly reports that it could not be verified. For #13, obtain the proposed hosted plan's profile list, inspect both snaps, and compare the same concrete endpoints on `foot` and any supported hiking profile with `hike_rating` evidence. Complete omitted #4 and rerun #3 or #12 as a control before scoring against 22/25.

Fetch the task branch and inspect its diff before continuing. The review fixes were verified with offline fixtures and the disposable local PostgreSQL cluster.
