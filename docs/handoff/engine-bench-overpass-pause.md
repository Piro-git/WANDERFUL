# Task handoff

- Task / branch: `codex/engine-bench-overpass-pause`
- Status: ready for review (draft PR); first full engine bench run pending a GraphHopper key
- Last writer: local; active
- Goal: make engine changes measurable without the planner model, and stop Overpass outages from costing every research request its wait.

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

## Checks

- `npm run build`: 574 files, no failures.
- `npm test`, run in a copy without spaces in its path: 2,389 passed, 0 failed, 18 skipped.
- Route acceptance: 10/10. `configure-research-app.js --check` and the release verifier self-tests passed.
- Engine bench smoke through the personal test lane, 2 cases (Overpass still down, so no shaping hints):
  - Ilsenburg → Schierke direct: 16.4 km, 24 % streets.
  - Amelinghausen lake: 8.8 km, 36 % streets, 30 % retraced.
- Not run: a full engine bench run. The personal lane's daily request cap is shared with the iPhone build, so a full run needs a separate free GraphHopper key.

## Risks

- A wrong outage signal pauses the optional lookups for 2 minutes. Routes then have fewer shaping hints, but nothing fails that would not have failed after the wait.
- Without a self-hosted place copy, place search also reads public Overpass and is paused as well. It then falls back to named places, as after a failed read. On 2026-11-20, production search answered in about 1 s while Overpass was down, so it does not read public Overpass.
- Engine bench stops are fixed examples. They do not replace the model bench for planner behavior.

## Remaining and next action

1. Provide a GraphHopper key file (ideally a separate free key), then record the baseline:
   `node scripts/run-engine-bench.js --graphhopper-key-file <file> --label baseline`
2. Review and merge. Production deploys from `main`.
3. Next lever: repair retraced loops instead of rejecting them (dead-end stops), measured with this bench.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before editing. Main may not include this unfinished task yet.
