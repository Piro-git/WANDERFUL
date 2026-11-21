# Handoff: world engine bench

Branch: `codex/global-engine-bench` (from `main` at d8e5cfc).

## Goal

Measure the routing engine in the same way worldwide, so that work goes to the weakest region
instead of to the area the bench happened to cover (13 German cases, 8 in the Harz).

## Done

- `backend/evaluation/engineBench/cases-world.json`: 40 cases in seven regions (5–7 each), hiking
  and trail running, loops and point-to-point. Stops are public OSM elements looked up with Nominatim
  on 2026-11-21. Anchors are geocoded places, not verified trailheads.
- `cases.json`: the German cases now name region `europe-germany` and a landscape.
- `engineBench.js`:
  - optional `region` and `landscape` per case (validated);
  - summary `byRegion` (routed share and medians per region) and `worstRegion`
    (fewest routed, then most street);
  - per-case `surfaceKnownShare` (route share with an OSM surface value);
  - per-case `waypointFailures` (role, index, snap distance);
  - Overpass mode `off` (an outage everywhere, stored answers unused);
  - `runEngineBench` takes `stopAfter`.
- `run-engine-bench.js`:
  - `--suite world`, `--region`, `--resume <results dir>`;
  - stops after the case that exhausted GraphHopper's daily credits and leaves that case for the
    resumed run.
- Tests: `test/engineBench.test.js` (+5).

## First measurements (smoke, 2026-11-21, Overpass outage, 5 + 2 cases)

- Takao (Japan): routed 10.9 km, 28 % streets, 8 % retraced, leg repaired.
- Cusco (Peru): routed 7.0 km, 43 % streets, 34 % retraced, extended.
- Katoomba (Australia): rejected, `excessive_backtracking`.
- Yosemite Mist Trail: rejected, `waypoint_snap_exceeded`. Vernal Fall was 715 m and Nevada Fall
  296 m from GraphHopper's snapped point, against a 100 m limit.
- Cape Point: rejected, `waypoint_snap_exceeded`. The geocoded cape node (start and end) lies 317 m
  from the walking network.
- Without Overpass, a waterfall, peak or cape coordinate has no path target. GraphHopper's snap
  then misses the 100 m limit. The German cases avoid this only because they replay Overpass
  answers recorded on good days, so the earlier bench flattered Germany.

## Next

1. After GraphHopper's daily reset, run both suites with the same engine:
   `node scripts/run-engine-bench.js --graphhopper-key-file <file> --suite world --overpass off --label "world baseline"`
   (continue with `--resume <dir>` if the credits run out), then the German suite with
   `--overpass off`.
2. Work on the weakest region's main failure. The first candidate is stops off the walking network
   without Overpass (snap fallback or own path data). This is step 2 of the plan: OSM place and path
   data that does not depend on public Overpass.

## Checks

- `npm test` (copy without spaces): 2,441 passed, 0 failed, 18 skipped.
- Build: 583 files.
- Route acceptance: 10/10.

## Continuation

Fetch this branch, read this file, and keep the key file outside the repository (never print it).
