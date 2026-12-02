# Go/no-go route fixes

- Branch `codex/go-no-go-route-fixes`, based on `origin/main` at `47533b4`.
- Local implementation ready for draft review. Live acceptance remains open.
- Goal is to address the backend failures from the [18/25 go/no-go run](https://github.com/Piro-git/WANDERFUL/pull/71) against the [22/25 launch bar](../release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).

## Outcomes and cost

| Prompts | Evidence and result | Marginal cost |
| --- | --- | --- |
| #1 · Lüneburg | [Baseline planner](https://github.com/Piro-git/WANDERFUL/blob/47533b4/backend/src/dynamicResearch/planner.js#L812) threw on one invalid `search_places` argument object. The [endpoint](https://github.com/Piro-git/WANDERFUL/blob/47533b4/backend/src/llmPlanning/llmFirstPlanningEndpoint.js#L314) turned it into a generic 503. The [planner](../../backend/src/dynamicResearch/planner.js) now returns a structured error for a known, addressable tool call and permits one repair turn per plan. It retains the original call and thought signature, keeps validation strict, and gives a localized retry message if the arguments fail again. | At most one extra selection turn in a plan that encounters invalid arguments, within the existing generation, selection, tool-call and time budgets. The bad call spends no map or routing lookup. Using the run’s historical prices, an illustrative late turn with 30k input and 600 billed output tokens costs about €0.023, against the measured €0.044 typical whole plan. |
| #5 · Leipzig | [Baseline planner](https://github.com/Piro-git/WANDERFUL/blob/47533b4/backend/src/dynamicResearch/planner.js#L99) restricted planner-level circuit repair to foot loops. The [circuit router](../../backend/src/dynamicResearch/circuitRouting.js) now tries circular reordering or a GraphHopper `bike` round trip at the requested distance after a rejected retracing ride. The stop-free option requires client support and no named, wished-for or required stops. When a stop misses the 100 m gate, the planner can reuse sourced alternatives for a new circuit. A required stop remains mandatory. | No added model turn for application-selected repair. Rejected retracing can use up to two spare routing attempts inside the existing circuit and request budgets. The sourced replacement fixture uses two routing calls total and avoids a model revision turn. |
| #19 · Yosemite Valley | The [candidate evaluator](../../backend/src/llmPlanning/llmFirstPlanningOrchestrator.js) measures reverse traversal of coincident arcs independently of waypoint and detour checks. Synthetic paths about 5.6 m apart form a valid loop with zero retracing. A loop with a shared stem measures about 0.67, and a pure out-and-back measures 1.0. Both stay rejected by the existing 0.45 loop limit. A terminal 422 explains the measured issue, including when excess detour is the primary rejection but retracing was also verified. It offers another start, distance or an out-and-back request. | No new model or routing budget. Existing foot correction can now act on validated retracing evidence alongside a detour rejection. |
| #8 and #18 · Bastei and Lake Constance | [PlannerViewModel](../../TrailMind/ViewModels/PlannerViewModel.swift) resolves the typed start on iOS via [NativeGeocodingService](../../TrailMind/Services/GeocodingService.swift) and `MKLocalSearch`. [The client](../../TrailMind/Services/DynamicResearchPlanningClient.swift) sends schema 3 with numeric `anchor` and optional endpoint coordinates. [The backend contract](../../backend/src/dynamicResearch/contract.js) receives those coordinates without anchor type or geocoding the name. The Nominatim replay bypassed [iOS location policy](../../TrailMind/Services/LocationResolution.swift), which already asks for a concrete start when intent produces the Saxon Switzerland alias. A water-body result can still be classified as a landmark or settlement, depending on Apple's metadata. Prefer a named landmark or ask for a mapped shore access point on iOS if reproduced. | Investigation only. No added provider calls. |
| #13 · Zermatt to Riffelsee | [The dynamic router](../../backend/src/dynamicResearch/routing.js) sends `foot` for hiking, and [request validation](../../backend/src/routing/routeValidation.js) accepts `foot` and `bike`. `hike_rating` is a path detail. The [prior account bench](global-engine-bench.md#observed-mountain-routing-limits-2026-11-21) recorded hosted `hike` being rejected and the offered profiles as `car`, `bike` and `foot`. The T2 bench observations are consistent with a profile limitation. Riffelsee's specific failure and any paid plan's profile entitlement remain unverified. Keep `foot` until a supported plan and identical-endpoint comparison establish a safe option. | Investigation only. No added provider calls. |

## Offline checks

Node 22.22.3 was used in both checkouts. Provider tests use injected fixtures. The 18 opt-in skips include database-backed tests, which were outside this run. The malformed-tool fixtures in those suites now expect one additional selection attempt when enabled.

| Check | `origin/main` at `47533b4` | Task branch |
| --- | --- | --- |
| `npm ci --ignore-scripts --offline` | Pass | Pass |
| `npm run build` | Pass | Pass |
| `npm test` | 2,492 passed, 0 failed, 18 skipped | 2,502 passed, 0 failed, 18 skipped |
| `node --test backend/quality-gates/routeAcceptance.test.js` | 10/10 | 10/10 |
| `node backend/scripts/configure-research-app.js --check` | Pass | Pass |

## Next live go/no-go

With separate approval, rerun #1, #5 and #19 and record result, selection turns, GraphHopper calls and latency. Confirm #1 can complete after a corrected lookup, #5 returns a real low-climb circuit or a specific refusal, and #19 only earns a loop pass for acceptable geometry. On the iOS app, rerun #8 and #18 and log whether Apple resolves a concrete start or the app asks the user. Confirm any Bastei result reaches the named landmark or explicitly reports that it could not be verified. For #13, obtain the proposed hosted plan's profile list, inspect both snaps, and compare the same concrete endpoints on `foot` and any supported hiking profile with `hike_rating` evidence. Complete omitted #4 and rerun #3 or #12 as a control before scoring against 22/25.

Fetch the task branch and inspect its diff before continuing. This work included no iOS build, live provider test, deployment, merge or environment/database change.
