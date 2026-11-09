# Planner failure paths — offline review, 2026-10-13

This package performs no migration, activation, deployment or live provider request. No change to SQL, grants, quotas, authentication, model, endpoint, prompt, routing/quality gates or iOS source. The spent continuation is not reusable. The arithmetic unused allowance (3 Google/2 GraphHopper) is not authorization for another attempt.

## What the actual run establishes

Parent source `1a9af8a7a473e539b816a24b8992c43363306b74`, immutable result SHA256 `c40c9e82ce621cb0773e16cb7c4b25be68481edd7e03c8e013d52a3f86b52a7d`: intent and geocode succeeded, Google discovery reported 2 queries/7 sources/7 supports/4747 attribution bytes and 1990 tokens, reading reported 3 reads/2 sources/7 supports and 11982 tokens. Four subsequent itinerary HTTP responses were 200. No GraphHopper route attempt occurred. Endpoint returned `internal_failure` after 83107ms; two private events were `unclassified`. New spend7G/1GH, combined backend9G/2GH, phone dormant0/0.

The saved result does not contain those four model responses, tool calls, arguments, source responses or the underlying exception. HTTP200 does not prove valid tool output. A particular planner/tool error CANNOT be reconstructed from this evidence. Synthetic scenarios below are independent coverage, not a replay of an unavailable transcript or proof of the real cause.

## Concrete findings and repairs

1. Known planner codes were excluded from private diagnosis; source validators threw `TypeError` with only a message, losing their machine-readable code. Add closed codes and stages without inspecting/logging arbitrary messages or stacks. Unexpected exceptions have `planner_unexpected_failure` plus the local stage.
2. The worker reprojected log events through a hand-written subset and dropped fields. Reuse the existing allowlisted event logger, retain at most8 events, and preserve the final public error code separately from the exact private code/stage/reason. An admission event is no longer misreported as an unclassified failure.
3. `steps:[null]` caused a property-access exception. Reject malformed step entries before filtering/history execution. Validate all call identities and tool names before executing any sibling: missing/blank/oversized IDs, replayed IDs, same-batch duplicates and terminal siblings fail closed before lookup IO.
4. Search/resolve argument value constraints were deferred to a source adapter, losing the tool-argument cause. Check the declared radius/category/name contract at the planner boundary. Retain the source adapter's independent validation. No coercion of JSON strings, fabricated ID, coordinate injection or extra argument accepted.
5. The interaction adapter previously ignored response lifecycle status. Execute synchronous function calls only from `requires_action`; `completed` without calls reaches the existing no-route failure, and missing/unknown/pending/failed/incomplete or completed-with-calls fail closed. Request/history format is unchanged.
6. Expected malformed-model/tool/source failures were mapped to a generic internal error. They now return the existing `research_unavailable` outcome. Genuine unexpected exceptions still return `internal_failure`. No fallback route or false success is introduced.

## Complete pre-route failure map

| Boundary | Failure or safe behavior | Private evidence |
| --- | --- | --- |
| Validated web envelope/context | Existing source/citation bounds and missing quality dependency still abort | Existing web stage/reason takes precedence; planner_web/context fallback |
| Access checking of disclosed candidates | Invalid/unavailable optional evidence becomes unknown access, never open; cancellation aborts | planner_access and cancellation code on abort; access limits unchanged |
| Turn reservation | Used plus held current-information/quality generations cannot exceed cap | planner_turn_budget; budget name/used/held/limit |
| History serialization/size | Size cap or genuine serialization exception aborts before interaction | planner_history; research_history_limit or unexpected code |
| Interactions HTTP | Existing one-attempt bounded HTTP parses JSON, rejects redirect/content/size/status errors | planner_interaction_http with existing provider error code |
| Interactions lifecycle/steps | Bad lifecycle, malformed steps, excessive steps or no function calls | planner_interaction_response; interaction_status/step_shape/no_function_call |
| Call envelope | Missing/repeated IDs, route with siblings, unknown tool | planner_tool_validation; bounded reason, known tool name only |
| Call budget | Per-call count reserved before tool work | planner_tool_budget; budget snapshot |
| Tool arguments | Wrong keys/types/values; undisclosed, duplicate or invalid route IDs | planner_tool_arguments; search_schema/resolve_schema/route_ids |
| Lookup budget | Search/resolution attempts bounded before IO | planner_lookup_budget; budget snapshot |
| Search/resolve adapter | Request, HTTP, source parse failures distinguished | planner_search_request/http/response and resolve equivalents |
| Lookup result | Bad array/record/state rejected before use | planner_search_result/resolve_result; search_result_shape/place_record/resolution_state |
| Empty/ambiguous/absent identity | Returned as evidence; never invent identity | Existing tool results unchanged; unknown IDs fail if selected |
| Duplicate search/resolution | No second lookup, duplicate result returned | Existing behavior and limits unchanged |
| Lookup outage after discovery | Existing candidates retained, lookup circuit opens, no source retry | Existing circuit test verifies one lookup then valid known-ID route |
| Tool result serialization | Any unexpected exception aborts before next turn | planner_tool_result with counters |
| First route admission | Excluded/too-many/duplicate selections return existing rejection; no route IO; review/route reservation cannot steal held quota | planner_route_budget; review_reservation/budget snapshot |
| Route adapter entry | Registered coordinates only; no change to routing contract | planner_route; route counter is a reservation, not proof of actual GH IO |

All diagnostic values are whitelisted codes/stages/reasons, one of3 known tool names, bounded counters (generations/tool calls/searches/resolutions/routes/registered places) and fixed budget names with bounded used/held/limit values. No call IDs, names, queries, source documents, prompts, coordinates, tool arguments, raw responses, signatures, arbitrary exception names/messages/stacks or secrets are added to diagnostics. Existing private route result content is unchanged.

## Provider contract checked

Official primary documentation checked 2026-10-13:

- [Interactions API beta reference](https://ai.google.dev/api/interactions-api): required output lifecycle status; function_call contains object arguments/name/id; function_result matches call_id. Tool-call example uses requires_action.
- [Stateless function calling](https://ai.google.dev/gemini-api/docs/function-calling#stateless-function-calling): store=false, full prior raw model steps including thoughts/signatures, followed by matching function results.

The existing stateless-history format matches this contract; it is preserved. No model/endpoint migration or tool-choice change is justified by the live evidence.

## Offline verification

300 selected fixture tests pass, including independent negative planner cases and8 loopback native backend flows. Initial sandbox runs could not bind loopback; rerun with only required local permission passed. Old HTTP fixtures missing the required lifecycle field were corrected to explicit requires_action.

10 continuation disposable-PostgreSQL tests pass. Their full composition subtest includes17 separate database-isolated worker scenarios: two successful full routes (search→route and search→named no-match→route), missing query/photo/text-limit failures, and12 pre-route failures (null step, missing ID, duplicate IDs, terminal siblings, unknown tool, invalid search/resolve arguments, undisclosed ID, invalid lifecycle, malformed source, a genuine injected unexpected exception, and four itinerary turns ending in text without a route). Negative cases assert the exact code/stage/reason in the stored result and zero GH-route/photo calls. The four-turn failure consumes7G/1GH as observed, but is not asserted to be the historical cause.

The synthetic discovery/read metadata matches the observed counts above using wholly synthetic source text/signatures/URLs. Successful three-tool planning consumes10G/2GH; the shorter two-tool case consumes9G/2GH. Both retain final current-information and quality checks, linked licensed photo metadata and image HEAD verification. Unknown/ambiguous identities remain unrouteable. All paid calls are simulated.

10 original disposable-PostgreSQL regression tests pass. The guarded historical fixtures, caps, original wave function and immutable old rows remain enforced. No SQL source changes.

Commands (from checkout; PostgreSQL runners from backend):

```sh
node --test backend/test/plannerFailureDiagnostics.test.js backend/test/dynamicResearch*.test.js backend/test/privatePlanningDiagnostics.test.js backend/test/researchLimitDiagnostics.test.js backend/test/routeAcceptance.test.js backend/test/stagedGenerateContentWebResearch.test.js backend/test/generateContentWebResearch.test.js
node src/ownerAccess/runRouteContinuationPostgresTests.js
node src/ownerAccess/runRouteAcceptancePostgresTests.js
node scripts/check-javascript.js
```

Node22.22.3; credential-cleared environment, LC_ALL=C LANG=C; PostgreSQL17 temporary loopback only, automatically removed. Exact logs/hashes and source commit are in the private review receipt. Root should review the behavioral validation changes as well as diagnosis propagation. Live effectiveness and the historical exact cause remain unproven. No next live action is prepared or authorized by this package.
