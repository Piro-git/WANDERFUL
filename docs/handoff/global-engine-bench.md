# Handoff: world engine bench

Branch: `codex/global-engine-bench` (reviewed against `main` at `c5415c9`; `main` at `1582f05`
merged in for the final review on 2026-11-28).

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
    (lowest routed share and measured street share as the tie-breaker);
  - per-case `surfaceKnownShare` (route share with an OSM surface value);
  - per-case `waypointFailures` (role, index, snap distance);
  - Overpass mode `off` (an outage everywhere, stored answers unused);
  - `runEngineBench` takes `stopAfter`.
- `run-engine-bench.js`:
  - `--suite world`, `--region`, `--dry-run`, and `--resume <results dir>`;
  - applies case and region filters before the limit;
  - saves an atomic checkpoint after each measured case and retries the case interrupted by
    sustained provider rate limiting when the run resumes;
  - checks the case selection, Overpass mode and provider mode before restoring a checkpoint.
- A partial run reports its unfinished count. The weakest-region ranking and aggregate
  baseline comparisons require a complete run.
- Focused fixtures cover filtering, the outage mode, measured surfaces, and a paused CLI run
  that rejects mismatched settings and resumes the pending case.

## First measurements (smoke, 2026-11-21, Overpass outage, 5 + 2 cases)

- Takao (Japan): routed 10.9 km, 28 % streets, 8 % retraced, leg repaired.
- Cusco (Peru): routed 7.0 km, 43 % streets, 34 % retraced, extended.
- Katoomba (Australia): rejected, `excessive_backtracking`.
- Yosemite Mist Trail: rejected, `waypoint_snap_exceeded`. Vernal Fall was 715 m and Nevada Fall
  296 m from GraphHopper's snapped point, against a 100 m limit.
- Cape Point: rejected, `waypoint_snap_exceeded`. The geocoded cape node (start and end) lies 317 m
  from the walking network.
- The Yosemite and Cape Point smoke cases missed the waypoint distance limit without Overpass.
  Compare both suites with Overpass disabled, since the German cases have recorded answers.

## Observed mountain routing limits (2026-11-21)

- In this provider/account test, the `hike` profile was rejected. The reported profile list
  was `car`, `bike`, and `foot`. The following cases used `foot`.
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

  These are measurements around the selected stops. Retry the same itineraries under another
  profile or provider to measure how much of the observed difference comes from the routing profile.
- Options to evaluate (a decision for the owner):
  1. A GraphHopper plan or setup that offers the `hike` profile or custom models (check
     availability, cost and terms; not measured here).
  2. A second routing provider with a hiking profile that uses `sac_scale` trails (for example
     openrouteservice `foot-hiking`). Its quota, licence and trail limits have to be checked first.
  3. Self-hosted GraphHopper with the `hike` profile (open source; needs a large server for the
     whole world).
  Each one has to show `hike_rating` honestly, because T2+ trails need sure footing.

## Next

1. Run both suites with the same engine and provider when a live-run budget is available:
   `node scripts/run-engine-bench.js --graphhopper-key-file <file> --suite world --overpass off --label "world baseline"`.
   For a paused run, repeat the original options with `--resume <dir>`. Run the German suite
   with `--overpass off` as well.
2. Work on the weakest region's main failure. The first candidate is stops off the walking network
   without Overpass (snap fallback or own path data). This is step 2 of the plan: OSM place and path
   data that does not depend on public Overpass.

## Checks

- Offline request validation: 40 world and 13 German cases.
- Focused engine bench fixture suite: 11/11.
- Route acceptance: 10/10.
- The backend build passed (584 files). The full suite passed 2,448 tests, with 18 skips, in a
  worktree without spaces. Two Python fixture tests in the original checkout hit URL-encoded spaces.
- Final review on 2026-11-28 after merging `main` `1582f05` (Node 22, no credentials, no provider
  calls): build 586 files without failures; full backend suite 2,453 passed, 0 failed, 18 skipped
  (the same `main` alone: 2,446 passed, 0 failed, 18 skipped); engine bench fixtures 11/11; route
  acceptance 10/10; `configure-research-app.js --check` passed; `--dry-run` for both suites passed.
- The PR changes only bench files, its test and this handoff. The deployed API does not import
  them, and `vercel.json`, `package.json` and the lockfile are unchanged.
- The complete live baseline remains pending.

## Continuation

Fetch this branch, read this file, and keep the key file outside the repository (never print it).
