# Independent correction feedback and current planning context

Base: `620aae3bce47857b64109e479ce066c1464e2418`. This is an offline product change, not a deployment or authorization package.

## Findings and behavior

The candidate evaluator previously returned from `verifyWaypoints` before measuring reverse arc overlap. The router, planner and private diagnostic filter also forwarded overlap evidence only when it was the primary rejection reason. Thus a valid provider path with both a missed waypoint and excessive overlap could supply only the waypoint problem to the one available correction.

The evaluator now measures reverse arc overlap once, after provider provenance, geometry and statistics validation. It retains the same primary rejection order. Only a complete, closed metric exceeding the existing threshold is added to correction feedback and private diagnostics. A missing or computationally incomplete metric never replaces an earlier waypoint failure. The dynamic router additionally suppresses it on a flat geometry/statistics conflict. This evidence does not establish route acceptance, a reached stop, access or safety. The correction receives both issues without another provider request.

Required identities are still enforced before routing and after a missed stop. Selecting a stop does not itself make it a user-required destination. Documented entrance topology remains distinct from a source POI center and from a confirmed visit. No source coordinates, 100m approach threshold, 45% loop-overlap threshold, distance range, route budget or native deadline change.

The planner previously appended a complete spatial-selection snapshot after each discovery/resolution and a capacity snapshot before each model turn. It now replaces only these app-owned snapshots by object identity and appends the new version. Model steps, function calls/results, opaque signatures, full source records and original constraints remain intact and in their original relative order. No source/model text is searched for deletion. The most recent spatial snapshot still describes all candidates in its bounded table; complete records remain separate.

## Validation

- 384 focused tests passed, no skips: dynamic research, routing, access, quality, media, native HTTP flow, planning, budgets, diagnostics, backtracking, and the new composition cases. Eight loopback HTTP tests require permission to bind a local socket; all provider HTTP is synthetic.
- JavaScript syntax/build check: 488 files, zero failures.
- The same eight new tests fail on the unmodified base: seven lack independent correction/private evidence, one retains obsolete snapshots. With the fix all eight pass.
- Production composition tests run actual Google research/interaction/quality adapters, map lookup/access/media adapters, GraphHopper transport normalization, candidate evaluation, planner and acceptance checks against injected HTTP responses. They exercise simultaneous failures in three synthetic regions, unreachable required identity, a still-overlapping correction, quality rejection, and missing photos. Positive fixtures require validated geometry, quality and licensed reachable images. Model choices are scripted: these tests prove the contract and propagation, not improved live model choices.
- Existing short shared-access-stem cases remain accepted and out-and-back/overlap cases rejected. The 10,001-point/100km metric fixture completed with 10,000 indexed pieces and 56,127 comparisons (about 19ms in this run). The 20,001 repeated-one-metre-traversal case stopped at the existing work cap (about 199ms). A new combined incomplete-metric/waypoint case retains its waypoint rejection. These are local CPU observations, not end-to-end provider latency.
- Two pre-existing diagnostic tests also failed on the base because their optional lookup scenarios omitted `required:false`, now defaulting to required. Only those fixture calls were made explicitly optional; the required-destination production guard is unchanged.

Reproduce the focused suite from the repository root:

```sh
node --test --test-concurrency=2 backend/test/dynamicResearch*.test.js backend/test/backtracking*.test.js backend/test/llmFirstPlanning*.test.js backend/test/routeCorrectionFeedback.test.js backend/test/loopCorrectionComposition.test.js backend/test/plannerFailureDiagnostics.test.js backend/test/interactionMetrics.test.js backend/test/planningCallBudget.test.js
cd backend
node scripts/check-javascript.js
```

## Context bytes and remaining uncertainty

The synthetic sequential-resolution fixture preserves source and model items byte-for-byte. Its serialized input history changes as follows (UTF-8 bytes; excludes the identical transport wrapper/tools):

| Turn | Base append-only history | Current history | Saved |
| --- | ---: | ---: | ---: |
| 1 | 18,070 | 18,070 | 0 |
| 2 | 24,431 | 19,349 | 5,082 |
| 3 | 30,766 | 20,588 | 10,178 |

An isolated probe on the base independently confirms the append-only sizes. No model turn or source lookup is removed. Lower byte count does not prove lower provider latency. Web research, required resolutions, final conditions, quality review and images remain necessary work; this change does not demonstrate the 120-second native target.

The prior actual run's first route geometry and selected IDs were not retained. Its 106.241m missed selected stop does not prove an explicit user-required place or excessive overlap in that same first path. The second path's measured 91% overlap and 124.006-second planning failure are real observations, but cannot be replayed from missing geometry. Do not describe this fix as a proven cause/fix of that live failure. A future separately authorized live result must establish candidate quality and timing. Earlier one-shot grants remain consumed; no SQL, deployment, phone or budget changes are included.
