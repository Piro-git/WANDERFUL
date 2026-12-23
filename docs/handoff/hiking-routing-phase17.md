# Hiking phase 17 — separate shaping points, 2026-12-20

Branch `codex/hiking-routing-phase17` follows Phase 16 2a159e5 and includes verified main 4cabc8b. Backend draft only. No deployment, merge or iOS edits.

- Interactive multi-day hikes using Geoapify or openrouteservice can keep three highlights and add up to two internal OSM trail forks on the primary route. Other profiles and the model/client stop limit stay unchanged. One bounded archive lookup can probe the middle and two flanks of a documented street run of at least 1,600 m. Prefer a same-side pair bracketing the midpoint within one leg, with a single-fork fallback. These are selection heuristics, not evidence that the two forks connect.
- Use the existing optional routing attempt. Check every point, retain source evidence and strip internal visits, waypoint checks and zero-length arrival announcements. Nonzero hidden arrivals reject the trial. Preserve conditions, constraints, requested stops, measured quality and original fallback. Partial pavement comparison counts unknown original surface as unpaved and unknown trial surface as paved. Exact-share consumers remain strict.
- Four authorized Geoapify calls, all HTTP 200. No Gemini, web search, additional provider or paid upgrade. Public endpoints Ilsenburg and Thale, fixed highlights resolved from the local names archive, local junction archive. Offline replay through the planner with fixed model selection reproduced both decisions. No credentials or response payloads saved to Git. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

| Highlights | Original km | Trial km | Reverse overlap original → trial | Decision |
| --- | ---: | ---: | --- | --- |
| Elversstein, Ziegenkopfturm, Großvaterfelsen | 40.706 | 41.579 | 1.32% → 3.28% | Keep original |
| Brocken, Böser Kleef, Prinzensicht | 60.403 | 61.418 | 16.15% → 17.26% | Keep original |

Both trials passed seven ordered waypoint checks and emitted exactly three intermediate arrivals. Both had more retracing. The second showed a conservative pavement improvement (original at least 45.9%, trial at most 43.4%). Neither established better overall hiking or forest quality. No live ORS, app navigation or field test. Next evaluate connected trails between candidate forks before spending the optional routing call, without weakening the retracing guard.

## Checks

Node 22.22.3 locked install and build passed. 96 targeted tests, 10 acceptance tests and research configuration passed. Backend total 2,711 passed, 18 skipped, one historical stagingPhase1V2DiffCheckEvidence failure also observed on the identical main revision during Phase 15. No fresh main suite in this draft. Repeat both before merge.
