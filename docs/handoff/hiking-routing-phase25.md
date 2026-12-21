# Hiking routing Phase 25

Branch `codex/hiking-routing-phase25` continues Phase 24 at f81e42d with main 4cabc8b already incorporated. Backend draft only. No deployment, config or data changes.

## Decisions

- For interactive single-day hiking loops with a forest request and usable shaping points, try a distinct sourced circuit even if the first accepted route looks adequate. Keep two route calls in reserve, recheck time before starting the optional call and give it a 4.5 second cancellation signal. No change to plan limits. A plan may consume one more routing request.
- Compare accepted paths from the same provider with the same selected stops in order. Preserve reached wishes and recheck local restrictions. A successful wish repair supersedes the original comparison. Automatic start selection remains off. The alternatives use the same start.
- Reuse the existing paired forest lookup (24 samples per path). Treat the result as an estimate. Missing, invalid or declining woodland evidence cannot promote a contender. Require at least three extra woodland hits or a meaningful improvement in walking evidence. Check street runs, path and track shares, pavement bounds, reverse overlap, effort and target distance. A path classification alone does not establish a natural surface.
- Margins are provisional. The distance error may grow by at most three percentage points. Allow at most 50 m more reverse overlap and 100 m more continuous street. Retain all existing hard acceptance checks. No change to multi-day or point-to-point ranking.

## Checks and next action

Node 22 build passed (613 files), 90 focused tests and 10 route acceptance tests passed. Research configuration verified. Full suite passed 2,733 with 18 skips and one historical diff-check failure. The checkpoint whitespace diff output is identical on origin/main and Phase 24. Task diff clean. No full main rerun, iOS changes or device tests. Offline fixtures verify selection, not real-world improvement. The subsequent authorized trial is recorded below.

## Public Lüneburg trial, 2026-12-21

Phase-specific permission for four Geoapify routing requests only. Four HTTP 200 responses with mode hike, no Gemini, paid tier change or other keyed service. Public OSM trail fork near Tiergarten (53.2110767, 10.4206259), 5 km loop. Phase 9 archive supplied the junctions. Replayed the measured responses in the interactive planner with the same candidate IDs and local fixtures for discovery. This isolates circuit ranking and does not test geocoding, the phone or the production deployment.

- First automatic pair rejected with 89.9% backtracking.
- West accepted, 4,539 m, 55 m ascent, 1,337 m reverse overlap, 40.6% paved and longest documented street run 506 m.
- East accepted, 4,343 m, 64 m ascent, 1,754 m reverse overlap, 12.9–15.9% paved and longest documented street run 194 m.
- Southeast control with two separately chosen mapped junctions accepted, 4,306 m, 53 m ascent, 1,388 m reverse overlap, 49.2% paved and longest documented street run 844 m. Outside the automatic shortlist.
- Street classifications incomplete. A paved way may run inside woodland. No assertion about path width, access or current conditions. The production-style five-second forest lookup timed out. With unknown shares, planner replay compared West and East, keeping West. East adds 417 m of overlap and misses the target by an extra 196 m. Either exceeds the Phase 25 margins.
- Independent local check using the checksum-verified Geofabrik Niedersachsen extract, snapshot 2026-12-20 21:21:20 UTC. Clipped with osmium, tested 24 rounded, equal-distance interval midpoints per path against mapped forest and wood polygons including holes. West 16/24, East 20/24, Southeast 12/24. Replaying with those shares still selected West. These sampled hits are estimates. No local forest fallback is deployed.
- Next prioritize junctions that avoid a shared approach before spending a route call. Test shorter overlapping legs at comparable forest coverage. This sample does not justify loosening acceptance rules or claiming a general improvement.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) via [Geofabrik](https://download.geofabrik.de/).
