# Hiking routing Phase 26

Branch `codex/hiking-routing-phase26` continues Phase 25 at 6cce164 with main 4cabc8b incorporated. Backend draft with no deployment or configuration changes.

## Decisions

- With the optional junction archive, consider six turns per sector instead of three. Rank the existing bounded circuit proposals using repeated edges on three estimated legs through shared OSM nodes. A graph is only a hint. It omits paths and uses chords. Every proposed route still requires provider geometry and acceptance. No extra routing allowance.
- Add a local, opt-in OSM woodland source. See scripts/osm-junctions/README.md for preparation and operating limits. The lookup shares the existing 24 sample points per path. The whole batch must be covered. No world database, hosted files, scheduled refresh or general coverage claim.
- Future work should test additional departures and regions, especially where the partial graph promotes a bad pair. Monitor latency and memory in dense networks. Keep checking actual reverse overlap.

## Public trial, 2026-12-21

Three authorized Geoapify hike requests returned HTTP 200. No Gemini. Same 5 km target and public Lüneburg trail junction as Phase 25. Used 254 candidate junctions from the Phase 9 archive. Separately rebuilt 1,094 woodland features from checksum-verified Geofabrik Niedersachsen (2026-12-20 21:21:20 UTC) with interior coverage [10.36, 53.16, 10.49, 53.26]. No credentials or raw provider responses in Git.

1. Topology-favoured proposal failed acceptance at 88.3% reverse overlap. Its partial graph estimate was misleading.
2. Accepted 4,797 m, 60 m ascent, 88.9 m reverse overlap, 31.2–36.1% paved, longest documented continuous street 191 m. Local woodland hits 18/24.
3. Separately tested third proposal failed at 51.3% reverse overlap.

Offline planner replay verified the candidate IDs and returned the second path after two attempts, with the access source unavailable. The new shortlist and rejection checks together yielded this result. The winner did not receive a topology bonus. This single comparison with the Phase 25 winner (4,539 m, 1,337 m reverse overlap and 16/24 woodland hits) cannot establish general improvement. No end-to-end phone or production test.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) via [Geofabrik](https://download.geofabrik.de/).

## Checks

Node 22.22.3 build checked 617 files. 107 focused tests, 10 route acceptance tests and research configuration passed. Full backend suite 2,736 passed, 18 skipped, one historical committed-range whitespace failure. The failed diff check produced identical output on main and the Phase 25 base. No full main rerun or iOS build for this draft. Task diff checked separately.
