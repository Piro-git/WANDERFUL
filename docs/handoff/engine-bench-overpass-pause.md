# Task handoff

- Task / branch: `codex/engine-bench-overpass-pause`
- Status: reviewed, merged with main, ready to merge
- Last writer: local; active
- Goal: make engine changes measurable without the planner model, stop Overpass outages from costing every research request its wait, and repair walked-back loops without Overpass.

## Background

The route quality bench on 2026-11-20 could not judge PR #32.
- Two cases failed in web research before routing, and two were rejected for retraced paths.
- Both public Overpass endpoints were down: the primary answered 502, the replica stayed silent.
- The planner's access phase waited 16 s per request: two access checks of 8 s each.
- That bench also runs the model, which plans differently each time, and allows only 10 requests a day. A few percentage points of street share are hard to see that way.

## Completed and decisions

- **Engine bench** (`backend/evaluation/engineBench/`, `backend/scripts/run-engine-bench.js`).
  - 13 fixed itineraries with public OSM stops: Harz, Heide, Saxon Switzerland, Black Forest.
  - Each case runs this checkout's access lookup, nearby junction lookup and circuit router, with the planner's 5 route calls.
  - GraphHopper is reached either through a local key file or through the deployed `/api/route` of the personal test lane.
  - Overpass answers are recorded per case (gitignored) and replayed at their recording time, so shaping hints stay the same between runs.
  - The report shows street share, streets plus paved footways, retraced share and distance fit, with a baseline comparison.
- **Overpass outage pause** (`withOverpassFailover` in `composition.js`).
  - The pause starts when one read finds neither instance answering: a 502–504 from the replica, a refused connection, or no answer past the primary's 2.5 s wait.
  - For 2 minutes after that, reads through the same underlying fetch answer 503 at once.
  - The public lane shares one fetch, so later requests skip the wait as well.
  - An early caller cancel does not pause.
  - The lookups are optional, so routing continues without their hints, as after a real failed read.
- **No repeated waits within one request.** After an access outage, later access checks in the same request return `unknown` (`source_unavailable`) without another read. Previously each new batch of places waited again.

- **Leg repair** (`src/dynamicResearch/legRepair.js`, used by `createDynamicCircuitRouter`).
  - When no mapped trail junction is known (public Overpass has been overloaded for days), the circuit router had one attempt: a walked-back loop was rejected, a weak one kept.
  - Now, for a walking route rejected for retracing, or accepted with a retraced share above 25 % or streets above 40 %, the router asks GraphHopper for `alternative_route` paths between the ends of the weakest leg (one probe call, 2 credits).
  - The best alternative that lowers the weakness by at least 5 points replaces that leg between the same snapped points. A second probe may replace one more leg when calls are spare.
  - The stitched route keeps GraphHopper's statistics: instruction sums for distance and time, ascent summed over the unsimplified 3D points (matches GraphHopper's own value, checked live). It runs the full route check again without another call.
  - This works with three stops, where a free-plan request has no room for another via point. A via-point variant was tried first and rejected for that reason.
  - Budget: probes come out of the router's calls. An accepted route probes only with the planner's two reserved calls left; a rejection probes with the router's remaining calls.
  - Mapped trail junctions keep priority: with sourced shaping there is no probe. A failed or non-improving repair returns the original result unchanged.
  - The accepted route's `circuitEvidence.legAlternatives` names the replaced legs. Campaign replay skips probe responses.

## Engine bench results (dev key, 2026-11-21, Overpass overloaded, so no shaping hints)

Same 13 itineraries, without leg repair → with leg repair (`results/2026-11-21T13-05-46-160Z` → `2026-11-21T13-26-07-997Z`, local only):

- Routed 7 → 8 of 13. Median retraced 28 % → 13 %, median streets 33 % → 31 %.
- Goslar trail run: retraced 44 % → 2 %, streets 41 % → 36 %.
- Amelinghausen lake: retraced 30 % → 12 %, streets 36 % → 26 %.
- Bad Harzburg flat: rejected → 8.0 km, retraced 13 % (streets 47 %).
- Still failing: Thale (stop off the graph), Schierke forest (no alternative paths), Bastei and Triberg (loops far below the requested distance), Lüneburg (distance). Brocken: the good alternative exceeds the 18 km limit.

## Checks

- `npm run build`: 574 files, no failures.
- `npm test`, run in a copy without spaces in its path: 2,389 passed, 0 failed, 18 skipped.
- Route acceptance: 10/10. `configure-research-app.js --check` and the release verifier self-tests passed.
- Engine bench smoke through the personal test lane, 2 cases (Overpass still down, so no shaping hints):
  - Ilsenburg → Schierke direct: 16.4 km, 24 % streets.
  - Amelinghausen lake: 8.8 km, 36 % streets, 30 % retraced.
- After merging main (#36–#44, incl. the waterfall approach and the ride repeat repair, which applies to rides only while leg repair applies to walks): `npm test` 2,429 passed, 0 failed, 18 skipped; build 583 files; route acceptance 10/10. New tests in `test/legRepair.test.js`. The engine bench on the merged state gives the same results.
- Review fix: a point-to-point repair over two legs is bounded at 25 % over the unrepaired route, not over the first repair.
- Full engine bench runs with a separate free dev key (key file outside the repository, never printed).

## Risks

- A wrong outage signal pauses the optional lookups for 2 minutes. Routes then have fewer shaping hints, but nothing fails that would not have failed after the wait.
- Without a self-hosted place copy, place search also reads public Overpass and is paused as well. It then falls back to named places, as after a failed read. On 2026-11-20, production search answered in about 1 s while Overpass was down, so it does not read public Overpass.
- Engine bench stops are fixed examples. They do not replace the model bench for planner behavior.

## Remaining and next action

1. Review and merge. Production deploys from `main`.
2. Next levers, measured with this bench: loops far below the requested distance (Bastei, Triberg), stops off the walking graph (Thale), and the street share of short town loops.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before editing. Main may not include this unfinished task yet.
