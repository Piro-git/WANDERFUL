# Task handoff

- Task / branch: `codex/short-loop-extension`
- Status: ready for review (PR)
- Last writer: local; active
- Goal: walking loops far below the requested distance (stops close together) reach the asked length without dropping or adding stops, and without Overpass.

## Background

The engine bench after PR #35 still rejected three loops for length.
- Triberg: 2.1 km against 7 km.
- Bastei: 4.2 km against 9 km.
- Lüneburg: rejected for distance.
- Leg repair cannot add that much: an alternative leg is at most about twice as long.

## Completed and decisions

- **Loop extension** (`LOOP_EXTENSION`, `createLoopExtensionProbe`, `extensionDistance` and `chooseLoopExtension` in `legRepair.js`; `planExtension` in the circuit router).
  - When it applies: a walking loop with stops, no mapped trail junctions, rejected for retracing or distance, and below 80 % of the requested distance.
  - What it does: GraphHopper is asked for a `round_trip` at the stop farthest from the start, which leaves the town behind. The round trip covers 90 % of the missing length, costs one probe and 2 credits.
  - How it joins: the round trip starts and ends at that stop's snapped point. It is inserted there, and the extended route runs the full route check again.
  - Second try: GraphHopper's round-trip length varies a lot with the seed. A second probe (seed 29) asks for the length scaled by how far the first one missed. It runs only while router calls remain.
  - What it requires: the extended route must lie within 80–130 % of the target and the hard maximum, with a retraced share below 45 %.
  - Order: extension runs before leg repair, because only extension can add the missing length.
- **Detour limit.** The evaluator checks a loop against 3.25 times the straight lines between its stops. A stitched round trip is exempt, as round-trip requests already are: `insertedRoundTripMeters` is subtracted before the ratio.
  - The field is internal to the circuit router and accepted only for loops.
  - It must be smaller than the route, otherwise the route is rejected for `invalid_statistics`.
- **Round-trip via points.** A round trip's own generated via points (zero-length `sign 5` instructions) are dropped, so only real stops mark legs.
- **Evidence.** `circuitEvidence.loopExtension` names the stop. Campaign replay skips round-trip probes.

## Engine bench (dev key, Overpass still overloaded)

Baseline is the merged PR #35 run (`2026-11-21T14-00-46-630Z`); with extension `2026-11-21T14-15-22-007Z` (local only).

- Routed: 9 → 10 of 13 in this run, 8 → 10 counting the earlier bench.
- Lüneburg: rejected → 9.2 km, 33 % streets, 11 % retraced.
- Triberg: rejected → 6.1 km, 42 % streets, 27 % retraced.
- Bastei: still rejected. Two round trips missed the length window: GraphHopper returned 9.0 km and 7.4 km for asked 4.3 km and 2.1 km.
- All other cases are unchanged.

## Checks

- `npm test` (copy without spaces): 2,433 passed, 0 failed, 18 skipped.
- Build: 583 files.
- Route acceptance: 10/10.
- New tests are in `test/legRepair.test.js`: the extension, the detour exemption bounds, the replay skip (also for a refused probe) and the leg-repair fallback after a rejected extension.

## Review (2026-11-21)

- If an extension is rejected when it is measured, the leg repair against retracing still runs for the original itinerary. Before, the router stopped there.
- The extension's retracing limit now comes from the route policy (`maximumLoopBacktrackingRatio`) instead of a copied 0.45.
- Campaign replay drops a refused repair probe, so it no longer reports partial evidence.

## Risks

- An extended loop is a lollipop: stop, round trip, then on. It reaches the asked length with GraphHopper ways, but it is not a planned highlight. It is never presented as one, and the only evidence is `circuitEvidence.loopExtension`.
- Round-trip length is noisy, so some short loops stay rejected and go back to the model as before.

## Remaining and next action

1. Review and merge. Production deploys from `main`.
2. Possible next steps:
   - A third extension try for rejected loops, at the planner's cost.
   - Stops off the walking graph (Thale).
   - Splitting itineraries for more than 3 stops.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before editing.
