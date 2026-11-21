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

## Main finding: the free GraphHopper plan cannot route mountain trails (2026-11-21)

- GraphHopper's `foot` profile does not use ways tagged `sac_scale=mountain_hiking` (T2) or harder.
  The `hike` profile, which does, is refused on this plan: "can only be one of [car, bike, foot]".
  Custom models are not available on the free plan either.
- Vernal Fall: the Mist Trail (T2) passes 47 m from the waterfall node. `foot` snapped the waterfall
  715 m away; the route's `hike_rating` never exceeds 1.
- Lac Blanc (a T3 path at the lake): `foot` snapped the lake 2,025 m away and routed 13.1 km from
  La Flégère; `hike_rating` never exceeds 1.
- Share of trail length within about 400 m of the bench stops that is T2 or harder, from OSM
  (OpenStreetMap API, 147 points, path/footway/track/steps/bridleway):

  | Region | T2+ trail share |
  |---|---|
  | europe-germany | 8 % |
  | asia | 11 % |
  | oceania | 12 % |
  | europe | 15 % |
  | africa-middle-east | 17 % |
  | north-america | 21 % |
  | latin-america | 22 % |
  | europe-alps | 35 % |

  The engine is therefore systematically better in low hills like the Harz, and loses trails in
  every mountain region. This comes from the provider plan, not from the engine's rules.
- Ways to close it (a decision for the owner):
  1. A GraphHopper plan with the `hike` profile or custom models (paid).
  2. A second routing provider with a hiking profile that uses `sac_scale` trails (for example
     openrouteservice `foot-hiking`). Its quota, licence and trail limits have to be checked first.
  3. Self-hosted GraphHopper with the `hike` profile (open source; needs a large server for the
     whole world).
  Each one has to show `hike_rating` honestly, because T2+ trails need sure footing.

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
