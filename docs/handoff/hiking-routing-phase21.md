# Hiking phase 21 — compare highlight sequences, 2026-12-21

Backend draft on `codex/hiking-routing-phase21` after Phase 20 2600897, including verified main 4cabc8b. No iOS change, deployment or merge.

- Multi-day point-to-point hike selection now receives up to two optional ordered lists of mapped IDs, one per feasible size (two or three routed highlights). The model can use the full registry or choose different stops. Extra nearby highlights remain independent.
- Bound the shortlist by required identities, wishes and position. Respect exclusions, failed identities, mandatory names and kinds, previously tried sequences and the maximum distance lower bound. Compare spacing, chord detours, diversity and documented approach endpoints. An observed single neighbour is a weak penalty only. The approach sample is incomplete. Neither path connectivity nor actual retracing follows from this heuristic.
- When model fallback is enabled and eligible, a flexible multi-day trip without a named trail can try the top sequence within the existing two-proposal limit. Keep the existing routing, constraints, conditions and fallback disclosure. Selection needs no extra service or credentials.

## Public Harz test

Three authorized Geoapify requests, all HTTP 200. Local selection from six public names resolved in the place archive, without live Gemini, access lookup or later street optimization. All selected targets reached in provider checks. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

Ilsenburg to Thale, reverse overlap includes both directions. Paved ranges round outwards to include unknowns.

| Selection | Distance | Reverse overlap | Paved |
| --- | ---: | ---: | ---: |
| Free choice, Elversstein, Ziegenkopfturm, Großvaterfelsen | 40.706 km | 536 m | 43.1–52.2% |
| Required Brocken, Elversstein, Großvaterfelsen | 60.305 km | 7,759 m | 56.5–59.2% |
| Required Brocken, Ziegenkopfturm | 52.951 km | 8,037 m | 46.9–51.5% |

The Phase 20 winner (Brocken, Böser Kleef, Prinzensicht) had 9,743 m overlap and 37.2–40.7% paved after shaping. Changing optional stops reduced overlap in this example but increased pavement. Different stop sets and processing stages prevent a controlled quality claim. Next compare measured trade-offs after applying equivalent route refinement to each contender, with fixed user requirements and bounded calls. No field or full AI test.

## Verification

Node 22.22.3 locked install, 611-file build, 93 focused tests, 10 route acceptance tests, research configuration and staged diff check passed. Full backend run had 2,724 passes, 18 skips and two failures. The historical stagingPhase1V2DiffCheckEvidence failure persists. The stale or cross-run receipt test in stagingPhase1V2SingleSessionAdapter failed with admission_rejected and passed when rerun individually. No fresh main suite or iOS build in this backend draft. Repeat branch and main checks before merge.
