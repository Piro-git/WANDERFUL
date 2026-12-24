# Hiking routing Phase 27 — geographic replication

Branch `codex/hiking-routing-phase27` continues Phase 26 at cb6f906. Current main 4cabc8b is incorporated. Evaluation only, no runtime, service configuration or deployment changes.

## Method

One new public mapped walking junction per area, nearest to a fixed test coordinate. Same 5 km forest hike with no named stops or hard limits. Three unmodified junction proposals per area using the Phase 26 code. Record all candidates, including those beyond the point where the planner normally stops. Replay the measured results in order, asserting the waypoint IDs, with local woodland and simulated unavailable online access. No Gemini, web research, geocoding, production or device tests. Failure in this bounded loop flow does not imply there are no walks nearby.

Use the Phase 9 junction and Phase 26 woodland archives for Lüneburg. Other areas use checksum-verified Geofabrik extracts dated December 20, 2026. Preserve the source timestamp in osmium extracts. Build junctions and local woodland as described in scripts/osm-junctions/README.md. Recreate candidate order with the listed starts, activity hiking, loop, 5 km, allowJunctionLoop true, forest wish, empty companions and required places. The distance gate permits 4,000–6,500 m for this request. All other acceptance checks remain active.

## Observations

- Lüneburg, 53.2200624, 10.4101639. 374 forks. Accepted 4,402 m, rejected 49.4% backtracking, rejected 3,809 m. Replay selected proposal 1 after two calls. 0 m reverse overlap, 20/24 woodland samples, 58 m ascent, 10.2–15.5% paved, longest documented continuous street 393 m. Different departure from Phase 26.
- Luxembourg, 49.7924796, 6.3044626. 100 forks. Rejected 7,295 m, 7,351 m and 48.5% backtracking. No winner. Straight-line triangle perimeters of the first two were only 3,397 and 3,341 m. No pair had all legs connected in the partial archive graph. Just 23 forks were in the start component. Restricting the pool to that component in a separate offline diagnostic still produced three plausible pairs. Their actual walking distances and overlap remain untested.
- Harz, 51.8040985, 10.7692854. 130 forks, 126 in the same graph component. Accepted 4,025 m, rejected 45.1% backtracking, rejected 7,444 m. Replay selected proposal 1 after two calls. 1,510 m reverse overlap (37.5%), 9/24 woodland samples, 92 m ascent, 0–18.1% paved, street run unknown. Repeating the woodland test with polygons assembled from the whole Sachsen-Anhalt extract reproduced the same 9 hits. Despite the strongest topology bonus this loop has substantial retracing.
- Saxon Switzerland, 50.9669883, 14.0708849. 209 forks, 90 in the start component. Rejected 51.8% and 65.5% backtracking, then excessive detour. No winner. Both first and second pairs had a positive topology bonus. The third pair lacked a complete connection in the partial graph.

## Interpretation and follow-up

Only 2 of 12 proposals passed, yielding a result at two of four starts. Lüneburg was the only selected walk with low overlap and a majority of samples inside mapped woodland. This is a small diagnostic sample, not a coverage or reliability estimate. A graph gap may represent missing edges in the filtered archive. Woodland labels do not establish trail surface, current access or canopy.

Next compare a candidate with all legs in the start component against the geometrical shortlist, keeping a fallback for incomplete topology. Adapt later turn radii to observed distance error and avoid shared approaches after a retrace rejection. Do not relax hard gates. Check for a substantially better option before promoting an accepted but heavily retraced loop. Retest against the same departures with fresh authorization.

## Reproduction and checks

OSM node IDs in order, two per proposal. All dates and points are test data only.

| Start | First | Second | Third |
| --- | --- | --- | --- |
| Lüneburg | 444017951 / 402680950 | 294247487 / 973532753 | 12151928191 / 305488334 |
| Harz | 414232465 / 323977701 | 454558672 / 374262911 | 243412957 / 383738583 |
| Saxon Switzerland | 6463814069 / 599337215 | 5332064861 / 3564072405 | 393431637 / 393522005 |
| Luxembourg | 7913292813 / 429256596 | 6646813024 / 299023101 | 330659071 / 708057730 |

Twelve authorized Geoapify hike requests, twelve HTTP 200 responses. All four offline replays repeated the same decisions. No keys, provider payloads or personal routes in Git. Node 22.22.3 focused tests 107 passed, route acceptance 10 passed, configuration check passed, Python junction builder 3 passed. Documentation-only change. Full backend suite, build, main comparison and iOS checks not repeated.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) via [Geofabrik](https://download.geofabrik.de/).
