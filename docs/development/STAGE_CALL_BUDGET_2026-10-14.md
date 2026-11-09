# Stage-aware call budget — offline product/worker fix

The saved selection live run used 6 Google / 2 GraphHopper. Two separate named-place turns preceded the first route. Its first stop failed `source_to_path` at 112.01430079048102 m (limit 100 m, index 1 of 5). The old worker rejected selection turn four; HTTP normalization mislabeled the local limit as `provider_unavailable`. No CurrentInformation, quality or media completed. The old job, SQL, approval, results, counters and frozen deployment stage remain immutable.

## Shared contract and explicit tradeoff

`callBudget.js` shares request-local stage and total reservations between the planner and the acceptance transport. It does not grant authorization: the existing database still charges every Google/GraphHopper attempt and enforces 11/3. Local reservations happen synchronously before the durable reservation and HTTP. A failed reservation or HTTP never replenishes a slot. Intent/geocode are each bounded at one, initial research at two, CurrentInformation at three, quality at two, routing at two for this worker. Media and public-source adapters retain their existing bounds.

The old independent selection ceiling **changes from three to four**, solely inside the worker/product source. The overall **11 Google / 3 GraphHopper ceilings are unchanged**. Four is a maximum, not four slots added to the previous maximum allocation. Every selection step exposes actual remaining calls, holds the first route and one correction when available, and holds pending CurrentInformation plus a final quality review. Lookup tools are removed from a turn when they would consume those held calls; a noncompliant lookup fails before source IO. Original prompt, preferences, complete source records and grounding remain in context. No geographic hardcoding, generic-viewpoint substitution or geometry-threshold change.

| Path | Google composition | Total | Outcome |
| --- | --- | ---: | --- |
| Two source names batched, failed optional stop, one correction | intent 1 + initial 2 + selection 3 + current 3 + quality 1 | 10 | Complete synthetic proof |
| Two sequential source names, same failed stop, one correction | 1 + 2 + 4 + 3 + 1 | **11** | Complete synthetic proof |
| One lookup turn, quality-driven correction and second review | 1 + 2 + 3 + 3 + 2 | **11** | Complete synthetic proof |
| Two sequential lookups, first route passes geometry but quality requires correction | 1 + 2 + 4 + 3 + 2 | **12 needed** | Stops at 10 before correction; explicit `quality_revision_capacity` |

GraphHopper is one geocode plus at most two route calculations. The fourth row cannot fit 11: the reviewer sees `canRevise=false`/`finalReview=true`; a checked partial result is only valid under existing quality rules. A demanded correction fails explicitly rather than waiving a requirement or silently adding calls. A future change to the total ceiling would require separate review and authorization; none is proposed here. If the model obeys the batching instruction, two important names can be resolved in one Google turn using separate bounded source lookups. Batching is encouraged and tested, not assumed as a live guarantee.

## Required and optional destinations

Named resolution now declares `required` in the model tool schema. It means required by the user's request; discretionary research suggestions can be optional. Older tool arguments without the field default conservatively to required. Resolved required identities cannot be removed from a later route or downgraded by a duplicate optional lookup. An unresolved/ambiguous/unavailable required destination or a geometry failure at that destination stops explicitly. Optional failed stops may be replaced with other disclosed source records; required reached destinations remain selected. The original request still goes to final review. This is not proof that a language model will always interpret free-form user priorities correctly; it prevents the controller from silently dropping the required identities it has established.

## Error classification and minimal diagnostics

A typed local call-limit error survives the bounded Google HTTP adapter and GraphHopper normalization. The endpoint returns `research_budget_exhausted` (422); closed private fields retain the stage, used/held/limit and reason. True Google HTTP 503 remains a provider failure; true GraphHopper HTTP 503 returns routing-unavailable. No raw provider message is reflected.

Waypoint failure diagnostics additionally retain only target kind (`poi_node`, `poi_way_center`, `poi_relation_center`, `mapped_entrance`, endpoint), access state, numeric source-to-target offset and `poiVisitConfirmed=false`. Router validation still requires real topological evidence before using a mapped entrance; the 100 m approach check is unchanged. Both private logging boundaries allowlist these fields. No POI ID/name, coordinate, prompt or raw geometry is added to logs. The synthetic reconstruction matches the observed numeric failure but does not identify the actual historical POI or reconstruct its lost path.

## Verification and live gaps

An isolated copy of unchanged `d7c176b` reproduces two sequential resolutions, the exact 112.0143 m source-to-path failure at stop 1 of 5, and the blocked correction at 6/2. The updated real endpoint/accounted-worker/PostgreSQL composition completes the same shape at 11/3, preserving both required destinations, final CurrentInformation, quality and three licensed linked photos plus HEAD. Controls cover required unreachable/unresolved/omitted destinations, optional replacement, over-budget quality correction, all stage/total boundaries, replay and concurrent database caps, Google and GraphHopper HTTP failures, and two-stage diagnostic redaction.

The fixture uses synthetic rectangular geometry and provider responses, not the historical route. Fixture milliseconds do not predict real latency. Full real success under 120 seconds, the model's actual selection behavior and live source/media coverage remain unverified. No timeout changes, native builds, new phase, SQL mutation, live provider call, deployment, phone activation, domain change, push or merge are part of this fix. The old reviewed bundle is not executable with this new source. Root must review the new commit before any future action package is prepared.
