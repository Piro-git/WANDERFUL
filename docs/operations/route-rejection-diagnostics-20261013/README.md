# Private terminal route rejection diagnostics

This offline-only change follows the consumed source-read job from source `9f9687f0f6c56910346f700a93033190687eee12`. That live result failed with `research_no_acceptable_route` at `planner_route` after one route attempt. Its exact geometry rejection was not persisted and remains unknown. The immutable actual receipt has SHA256 `8daccaadd7008dc482e9d5d0324cad00c1f3716e1ea23a067e37abd2751f2b77`; the actual result SHA256 is `f5576dfe31e6c6636aea2a826c4352f97c7763daf445d0474485ce61f5d35f69`. This patch does not alter that evidence or establish live acceptance.

## Diagnostic behavior

Before the terminal rejection throws, capture its private source: router, local conditions, quality review, or review reservation. Router reasons use the finite enum from the existing validators. Quality review contributes only `quality_rejected` or `quality_revision_requested`, never model prose. Review reservation keeps its existing bounded used/held/limit counters and carries no route measurements.

The unchanged revision predicate now also returns its first blocking condition in the same order: route attempts, quality reviews, generations, tool calls, deadline. `available` means those gates still permit revision; a quality reviewer can nevertheless reject. The existing route-attempt counter accompanies the diagnostic.

Only rejection stages that already have validated statistics may disclose finite bounded distance, duration and ascent, plus requested distance and the signed measured-minus-requested distance difference. Missing statistics remain absent. Early geometry/statistics failures cannot disclose raw provider measurements. Unknown reasons, arbitrary fields, strings and nonfinite values are removed. The error projection and private logger independently apply the same closed filter. No prompts, coordinates, URLs, IDs, signatures, model prose or raw responses are added. Public error behavior is unchanged.

No route tolerance, safety validation, provider budget, SQL, deployment or iOS source is changed.

## Offline verification

- Focused planner/routing/quality/statistics/private-diagnostic regressions, including every current router reason, single-route termination, all revision blockers, reservation versus quality rejection, unknown reason and invalid numeric redaction.
- Complete composed worker with synthetic HTTP and isolated local PostgreSQL: an actual fixture geometry rejected for distance preserves the private diagnostic in the stored result, makes exactly five synthetic Google and two synthetic GraphHopper calls, and never proceeds to quality or photo checks. Previous success and failure fixtures remain covered.
- JavaScript syntax check and Git whitespace check.

## Recommendation for a later, separately reviewed action

Prepare exactly one new backend attempt with a hard cap of 12 Google and 3 GraphHopper calls. Three GraphHopper calls fund one geocode and at most two distinct route calculations, allowing one LLM correction using the first route's feedback. With the worker's existing budget mapping this means 11 planner generations and two routes. A concrete possible path costs 11 Google: intent 1, initial search/read 2, four itinerary turns including a correction 4, current-information work at most 3, final quality review 1. Twelve is a cap, not a guarantee: additional lookups, a second quality review, source outages or the unchanged native deadline can still end the attempt. Preserve all hard validation and the honest partial/reject decision.

Actual consumed backend usage is 18 Google / 5 GraphHopper. A future new 12/3 allowance would require a cumulative backend ceiling of 30/8 (versus the current authorized 22/5, an increase of 8/3). The existing four arithmetically unused Google calls do not authorize another job. Keep all consumed jobs/results unchanged and bind any future SQL and one-shot activation to the reviewed source, parent result and expiry. The separate dormant phone 12/3 remains conditional on actual backend PASS and Root review; including it would make the acceptance ceiling 42/11. Do not activate or deploy from this recommendation. Prepare and review the exact SQL/source/action bundle before requesting new human approval.
