# Task handoff

- Task / branch: `codex/nature-aware-shaping`
- Status: ready for review (draft PR); live effect not yet measured
- Last writer: local; active
- Goal: route hikes and trail runs over more trails and less asphalt without a paid GraphHopper plan.

## Background

The production GraphHopper package rejects custom models (`flexible_mode_unavailable`, probed on 2026-11-19 through the personal test lane). The walking cost model from PR #28 therefore falls back to the standard graph in production. This task improves what the planner chooses from on the standard graph.

Route quality bench on production (2026-11-19, 8 cases, before this branch): median street share 34 %. The town-edge loops were street-heavy: Lüneburg 49 %, Amelinghausen 52 %. Ilsenburg → Schierke was 40 %.

## Completed and decisions

- **Untagged trail junctions as shaping hints.** Previously only junctions of ways with explicit `foot`/`access` = yes/designated/permissive counted. Most paths and forest tracks carry no such tag.
  - Hikes and trail runs now also use junctions where two `path`/`track`/`bridleway` ways meet, unless a tag restricts walking: `foot`/`access` outside yes/designated/permissive, a conditional restriction, a barrier, or construction.
  - These targets carry the relationship `shared_node_on_trail_paths` and `trailJunction: true`. As shaping places their access state is `unknown` (reason `trail_class_without_access_tag`), never `documented`.
  - Biking is unchanged.
  - Decision: the walking profile already routes over these ways, so a hint on them adds no access claim. It only lets the planner steer toward them.
- **Nearby lookup reads untagged trails.** For hikes and trail runs the nearby lookup now also reads untagged trails. It returns only nodes within the 800 m target radius, to stay under the shared 256 KB response limit.
  - Barrier nodes beyond that radius are no longer seen.
- **Direct hikes and trail runs use GraphHopper alternatives.** For a direct trip without stops (no stroller/wheelchair), the router requests `alternative_route` (3 paths) in the same call.
  - An alternative replaces the first path only if streets plus paved footways drop by at least 5 percentage points, at most 25 % longer.
  - Each greener alternative runs every route check (hard limits, distance fit, road evidence). If none passes, GraphHopper's first path is checked as before, so a valid first path is never lost.
  - Alternatives are sent without the walking cost model: the standard graph serves them without flexible mode.
- The way-share measurement moved to `backend/src/dynamicResearch/wayShares.js` and is shared by circuit selection and the alternative choice.

## Checks

- Backend build: 560 files, no failures.
- Backend tests: 2,341 passed, 18 skipped, 2 failed. The 2 failures are `extract pipeline and SQL allow-list…` and `transform.py assigns the new kinds…`. Both fail only because this checkout's path contains a space, which reaches `python3` URL-encoded; they are unrelated to this change. They passed in a checkout without a space (see the receipt).
- Real-data check of the alternative choice: deployed GraphHopper through the personal test lane, selection applied locally.
  - Ilsenburg → Schierke: 16.5 km alternative chosen, 13 % instead of 24 % streets/paved footways.
  - Lüneburg → Amelinghausen and a short Lüneburg town trip: the first path was already best and was kept.
- Real-data check of junctions: public Overpass, three sample points.
  - Lüneburg Tiergarten (forest): 12 hints instead of 4.
  - Amelinghausen (lake): 5 instead of 2.
  - Lüneburg Kalkberg: 12, unchanged.
  - That answer was 208 KB before the node radius limit. The size after the limit was not re-measured, because the public Overpass endpoints were overloaded (timeouts and 502/504).
- Not run: iOS build (backend-only change), the live route quality bench on this code. The bench measures deployed code only.

## Risks

- Public Overpass is slow or overloaded at times. The nearby and access lookups are optional and time out after 5–8 s, so shaping then has fewer hints and routing proceeds unchanged. This also limited earlier shaping. A self-hosted Overpass or GraphHopper would remove the dependency.
- An alternative path can cost more GraphHopper credits than a single path (free package: 500 credits/day).

## Remaining and next action

1. Review and merge; production deploys from `main`.
2. Rerun the route quality bench with the same 8 cases and compare with `results/2026-11-19T19-14-29-164Z` (gitignored, local):
   ```
   node scripts/run-route-quality-bench.js --remote <PersonalTest.xcconfig> --case heide-luneburg-loop-en --case harz-quiet-forest --case harz-ilsenburg-waterfall-15 --case harz-bad-harzburg-flat --case harz-thale-gorge --case heide-amelinghausen-lake --case harz-goslar-trailrun --case harz-ilsenburg-to-schierke
   ```
3. Next levers: repeated-path share (3 of 7 loops above 25 %), and measuring forest share with a self-hosted data source.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file before editing. Main may not include this unfinished task yet.
