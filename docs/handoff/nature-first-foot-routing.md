# Trail preference in walking routes

Branch `codex/nature-first-foot-routing`, based on `83eb72a`, ready for review.

The dynamic planner now sends typed hiking and trail-running preferences to GraphHopper for connections between requested stops. The walking cost model favors paths and tracks by lowering priority on streets and known paved footways. A provider that rejects flexible routing can still calculate the itinerary on its standard graph. Dynamic requests for biking, wheelchairs and strollers skip the new walking preference.

When a circuit is shaped through optional junctions, the ranking now considers whether two mapped, permitted trail ways meet there. Circuit selection measures the combined length on streets and paved footways. It leaves ambiguous footway surfaces unknown and preserves the accepted fallback. A point-to-point request can use spare route budget and one free waypoint to try a documented trail junction off the measured path. A replacement must preserve the stops, improve measured road/paved-footway share by at least five percentage points and keep the detour within 25% of the original distance. The ordinary geometry and user-constraint checks still apply.

## Checks

- Backend build checked 559 JavaScript files. Full offline suite passed with 2,339 passes and 18 skips.
- All 10 route acceptance gates passed. The full HTTP fixture exercises optional-model rejection and the standard-graph fallback. The offline bridge also served both standard and alternative point-to-point requests.
- The arm64 iOS Simulator debug build passed. The initial dual-architecture attempt ran out of disk space.
- The offline outdoor quality evaluation and the research configuration check passed.

## Next check

Compare both versions on the same real prompts near a town with an adjacent trail network, using mapped way types, paved-footway length, the actual line, distance and requested stops. No live provider comparison or production deployment was performed. Road class and surface do not establish forest cover or proximity to traffic.

## Review before merge (2026-11-18)

- Diff reviewed. Merged onto current main (`1496640`), the backend build checked 559 files and the full suite passed 2,339 tests (0 failures, 18 skipped).
- No live provider comparison was run: no routing key is available in this environment.
- Caveat: `docs/handoff/route-shape-and-nature-20261104.md` records that the production GraphHopper package rejects custom models. If that still holds, the new walking cost model falls back to the standard graph in production (one rejected call per instance every 10 minutes). Only the junction-based selection for loops and point-to-point routes then takes effect. Check the plan before treating the cost model as live.
- `measuredStreetShare` now returns null when a route contains a road class outside the known street/trail sets (e.g. `other`, `construction`). Street-heavy detection is then skipped for that route. This is conservative and intentional.
