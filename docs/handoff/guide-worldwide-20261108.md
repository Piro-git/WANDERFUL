# Task handoff — worldwide highlights (Agent 3)

- Task / branch: `claude/guide-worldwide` (from `main` d118fd4), PR against `main`
- Status: ready for review
- Last writer: local; handed off after the PR
- Goal: a user in Tirol, Scotland or California gets real, checked highlights like
  in the Harz. The Supabase OSM copy stays the source for its area; elsewhere
  Geoapify (OSM records) and Wikidata answer.

## Completed and decisions

- `placeCoverage.js` + generated `placeCoverageRegions.js`: Geofabrik clipping
  polygons of Niedersachsen (incl. Bremen), Sachsen-Anhalt, Thüringen. A search
  circle (grown by 1 km) is `inside`, `partial` or `outside`. A test keeps the
  polygons equal to the refresh workflow's default `REGIONS`.
- `geoapifyPlaces.js`: POST `v2/places` with the key in `x-api-key` (never in a
  URL), `conditions:['named']`, one request per kind, `bias=proximity`. Raw OSM
  tags decide admission (e.g. lake needs `water=lake`, castle `historic=castle`
  or castle ruins). Ranking: OSM `wikidata` link first, then distance. No
  Geoapify kind for waterfall, gorge, swimming. Records keep `osm:<type>:<id>`,
  `provider:'openstreetmap'`, ODbL, `© OpenStreetMap contributors`, plus
  `distributor:'geoapify'` and `distributorAttribution:'Powered by Geoapify'`.
  Geoapify publishes no OSM version, edit time or data date, so `version`,
  `updatedAt` and `snapshotAt` are absent rather than estimated.
- `wikidataAreaPlaces.js`: WDQS `wikibase:around`, one query per kind (waterfall,
  lake, castle, cave, gorge), best-rank coordinate only, 100 m resolution limit,
  direct area/settlement classes excluded, sitelinks rank, same name within
  300 m merged. 8 s per query; timeout/overload = empty subset, 429 closes WDQS
  for the request. Records pass `assertWikidataPlace`; `category` is the kind.
- `worldwidePlaces.js`: shared kind strings and `mergePlaceRecords` (precedence
  Supabase > Geoapify > Wikidata; duplicates by OSM id, OSM `wikidata` tag or
  same name+kind within 250 m; equal per-kind share of 80).
- `placeSources.js`: only with `GEOAPIFY_API_KEY`. Inside → Supabase exactly as
  before; kinds `places.js` does not map yet → worldwide; partial → both; outside
  → Geoapify + Wikidata in parallel. Supabase outage inside → worldwide fallback.
  All worldwide sources down → `[]` + `named_fallback`. Stays outside the copy →
  `coverage_unavailable` (route stays show "unavailable", not "empty"). Named
  resolution outside: exact Geoapify OSM name tag, then the grounded Wikidata
  resolver. Without the key behaviour is unchanged.
- `composition.js`: wiring; Geoapify records skip the Overpass access check
  (access evidence is pinned to an OSM version they lack) → `unknown`.
- Minimal touches outside the brief: `personalTestService.js` passes
  `GEOAPIFY_API_KEY` to the personal lane; `recheck.js` accepts Wikidata stop
  URLs (saved routes with a Wikidata waterfall could not be rechecked).
- iOS (owned by Agent 1, minimal): `DynamicResearchStop.Source` gains provenance
  `.geoapify` (`updatedAt` now optional), validation for it, Wikidata stops may
  carry waterfall/lake/castle/cave/gorge, the stop allowlist knows the new shared
  kinds, and "Sources & details" shows "Powered by Geoapify".

## Checks

- Backend `npm test` on the committed tree: 2190 tests, 9 failing — exactly the
  9 pre-existing failures on `main` d118fd4 (baseline 2172 tests). One earlier
  run on the uncommitted tree also failed `staging readiness V1 offline runner`
  with `git_attestation_unavailable` under load; it passes alone and on the
  committed tree.
  New `test/worldwidePlaces.test.js` 18/18 (recorded fixtures, no live calls).
  `scripts/check-javascript.js`: 542 files, no failures.
- iOS (simulator, Xcode 26.5): DynamicResearchPlanningClientTests, RouteStaysTests,
  SavedRouteStoreTests, RoutePlanningEvidenceTests, WikimediaCommonsPhotoResolverTests,
  RouteCardStopPhotoTests — 114/114, including 2 new tests. Full iOS suite and
  phone not run.
- Live source probe (`scripts/local/probe-worldwide-places.js`, 12 km, viewpoint,
  peak, waterfall, lake; ~1 s per place): Stubai 18 viewpoints/20 peaks/2 lakes/
  0 waterfalls; Glen Nevis Ben Nevis, Steall Waterfall + 7 more; Yosemite Glacier
  Point, 18 waterfalls (Yosemite, Nevada, Bridalveil …); Ilsenburg Ilsefälle,
  Radaufall (one run hit the WDQS timeout, hence 8 s). No live planning was run.

## Remaining and next action

- Coordinator: live plans after merge (Tirol, Scotland, California, Harz).
- Agent 1: planner may pass `language` ('de'/'en') to `search` for Wikidata labels;
  wish coverage can read `category` for all sources. About screen could list
  Geoapify next to OSM/GraphHopper.
- Not covered: worldwide stays (iOS stays need OSM version/snapshot), swimming
  places, Geoapify lakes without `water=lake`, owner lane (no key there).
- Geoapify Free: 3000 credits/day, one per 20 places; ~4 credits per kind/search.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
