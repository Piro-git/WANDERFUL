# Hiking phase 19 — connected trail junctions, 2026-12-21

Backend draft on `codex/hiking-routing-phase19` after Phase 18 f4b9f90, including verified main 4cabc8b. No iOS change, merge or deployment.

For an interactive multi-day hike with Geoapify or openrouteservice and the junction archive, a measured street run of at least 1,600 m now triggers a connectivity check before the optional route attempt. Use the same three probes and archive read. Join eligible paths, tracks and bridleways by shared OSM node IDs within the snapshot. Bound the search, penalize reversals and skip the attempt if there is no suitable pair on one side within the leg. Shorter runs keep single-junction handling. All actual geometry, visits, conditions and quality checks still come from the existing routing and planner pipeline.

This is a prefilter. Tile coverage and omitted shape nodes limit the search. Chord lengths only rank candidates. Neither the exact connecting path taken by the router, woodland, legal access nor current trail conditions follow from graph connectivity.

## Public Harz comparison

Three authorized Geoapify routing requests out of four available, including both Phase 17 baselines from Ilsenburg to Thale. Local public place and junction archives. Replayed responses offline through the planner with fixed highlight selection, with three visible visits and five public waypoint checks in each result. No Gemini, ORS, field test or paid upgrade. No credentials or raw responses retained in the branch. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

- Elversstein, Ziegenkopfturm, Großvaterfelsen retained 40.706 km. No suitable connected pair was found. Saved the rejected Phase 17 trial call.
- Brocken, Böser Kleef, Prinzensicht changed from 60.403 to 61.523 km. The accepted trial passed seven waypoint checks. The longest classified street run fell from 4,693 to 4,067 m. The original had at least 45.94% paved surface and the trial at most 40.69% including unknowns. Reverse overlap remained 9,743 m counting both directions. Its share fell from 16.15% to 15.85% due to added distance. Phase 17's trial had 17.26% and was rejected.

Next evaluate absolute retracing alongside ratios across additional regions and compare fixed-stop runs to free-form plans. Two examples cannot establish general quality or more forest coverage.

## Verification

Node 22.22.3 locked install, build (609 files), 72 focused tests, 10 acceptance tests, research configuration and staged diff check passed. Full backend run before the last additional multi-way test had 2,716 passes, 18 skips and one historical stagingPhase1V2DiffCheckEvidence failure also documented on this main revision. The additional test passed in the focused run. No fresh main suite or iOS build in this backend draft. Repeat branch and main checks before merge.
