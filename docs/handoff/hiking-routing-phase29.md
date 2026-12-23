# Hiking routing Phase 29 — international validation

Branch `codex/hiking-routing-phase29` continues Phase 28 at 2349799, including main 4cabc8b. Evaluation only on 21 December 2026. No runtime, configuration, deployment or device changes.

## Two separate checks

1. Cold discovery. Call createLoopJunctionLookup with withOverpassFailover, no archive or snapshot, once per fixed center and again several hours later. Neither pass supplied usable junctions at any of the five centers. The primary returned 502 or did not supply a usable response before failover. The mirror returned HTTP 200 with a non-JSON page nine times. The remaining response (Takao, second pass) carried an OSM base date of July 24, outside the freshness limit. No route calls in this check. This measures source availability from this machine, not trail scarcity or production uptime.
2. Controlled routing. Build temporary junction archives with scripts/osm-junctions/build.py and forest snapshots from landuse=forest and natural=wood polygons using osmium and backend/scripts/build-forest-snapshot.js. Preserve PBF replication timestamps. As in Phase 27, use the nearest returned trail fork to each fixed center, then repeat the lookup there. This changes the start slightly and isolates routing from live discovery. No regional code or handpicked turns. Use planDynamicResearch, allowJunctionLoop, hiking, loop, 5 km, forest as sole wish, no named stops, companions or hard limits. Disable search and AI, simulate unavailable online access, use local forest evidence and live Geoapify. Stop when the planner stops or after three proposals per location. No geocoding or app UI tested.

Fixed centers (latitude, longitude) and OSM sources

- Vienna, Austria 48.2765, 16.3339 and Portland, USA 45.5365, -122.7126 — [BBBike](https://download.bbbike.org/osm/bbbike/) Wien and Portland, December 19.
- Como / Brunate, Italy 45.8207, 9.096 — [OSM France](https://download.openstreetmap.fr/extracts/europe/italy/) Lombardia, December 19.
- Takao, Japan 35.6314, 139.2674 and Rotorua, New Zealand -38.1569, 176.2739 — [Geofabrik](https://download.geofabrik.de/) Kanto and New Zealand, December 20.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

## Results with local map data

Connected forks are a subset of returned forks in the filtered walking graph's start component. Missing connections may be an artifact of filtering. Reverse overlap refers to measured retracing. Woodland hits are 24 samples against mapped polygons, not a canopy or accessibility check.

- Vienna 48.277021, 16.3336572 (61 m shift). 13 of 292 connected. Rejected 81.1%, 92.4% and 52.8% reverse overlap.
- Como / Brunate 45.8247612, 9.0965089 (453 m shift). 1 of 46 connected. Rejected 69.6% overlap, then 6,688 m outside the 4,000–6,500 m range, then 62.7% overlap. This was a shifted control, not a result at the requested center.
- Portland 45.5365274, -122.7125224 (7 m shift). 1 of 20 connected. First proposal selected at 5,576 m with 1,248 m reverse overlap, 16/24 woodland hits, 209 m ascent, 39.8–41.0% paved and a 404 m documented street run. Rejected 89.1% and 88.6% overlap on retries.
- Takao 35.6308225, 139.2683749 (109 m shift). 1 of 41 connected. Rejected 6,930 m, then 68.9% and 73.9% overlap.
- Rotorua -38.1570623, 176.2742334 (34 m shift). 31 of 66 connected. First proposal selected at 6,229 m with 1,652 m reverse overlap, 0/24 woodland hits, 287 m ascent, 0.6–0.7% paved and unknown street run. Rejected 2,976 m and approximately 100% overlap. Zero hits in the clipped polygon sample do not establish absence of trees.

All 15 authorized Geoapify calls returned HTTP 200. Two accepted, ten rejected for retracing, three rejected for distance. Only the second Rotorua pair had both turns in the start component. A connected pair alone does not ensure a good loop. Neither accepted result demonstrates a high quality 5 km forest walk. This small, nonrandom sample does not estimate worldwide performance.

## Offline connectivity diagnostic

Hold the original fork set fixed. Count reachable forks including the start over full local clips, joining shared node IDs only. Use undirected ways of 2–500 nodes, retain the archive access, barrier, conditional and sidewalk/crossing exclusions, and skip disused highways. Add each column cumulatively. No routing requests, distance limits or checks for actual public passage in this diagnostic. This can include long detours outside the original search radius.

| Area | path, track, bridleway | + footway | + steps | + service | + residential |
| --- | ---: | ---: | ---: | ---: | ---: |
| Vienna | 13 | 13 | 167 | 175 | 288 |
| Como | 1 | 1 | 1 | 1 | 46 |
| Portland | 1 | 1 | 1 | 1 | 5 |
| Takao | 1 | 1 | 1 | 1 | 1 |
| Rotorua | 31 | 31 | 45 | 45 | 45 |

Recommended next experiment: test fresh, versioned junction tiles by requested area with explicit missing coverage and failed-source states. Separately test short connector edges for ranking only, respecting stair and mobility constraints, with a penalty for street length. Keep turns on trails. Compare predicted shared approaches against actual router overlap before changing acceptance gates. Investigate isolated starts separately. Do not silently relocate real users. The connectivity experiment does not demonstrate improved routes.

## Checks

Node 22.22.3 build checked 618 files. 114 focused backend tests and 10 route acceptance tests passed. Research configuration verified. Offline replay checked ordered turn IDs and reproduced all 15 outcomes and both selections. No new full suite, main comparison or iOS build for this evaluation-only draft. No Gemini, production calls, keys, raw responses or map extracts in the change.
