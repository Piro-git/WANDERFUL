# Finding the right places (Agent 2) — 2026-11-07

- Task / branch: `claude/guide-places` (from `main` d118fd4)
- Status: ready for review
- Last writer: local; handed off to the coordinator thread
- Goal: the planner gets the places a local would name — along the whole route,
  best-known first, under slightly different spellings, and more kinds of highlight.

## Completed and decisions

- **Wishes start a search** (`selectionHints.js` `initialPlaceSearch`): accepts the
  app's old labels ("Views", "Water"), raw values ("viewpoint", "water") and
  `understanding.wishKinds` (read defensively; explicit wishes first, max 6 kinds).
  Forest/quiet/sunset name no mappable place and stay planner preferences. Overnight
  kinds stay with the route-stays search (`alpine_hut` → `hut`).
- **Search area**: loops search around the start (radius L/2); without a length the
  activity default (hiking 10, trail run 8, bike 25 km) or `maximumDistanceKm`.
  One-way routes search a band around the straight line start→end: half-width of the
  ellipse for the stated length, else a 1.4× detour, clamped 1–5 km; the circle around
  the midpoint (≤ 20 km) is filtered to that band (`corridor` in the search request).
  Ilsenburg → Brocken: band 4.3 km; Ilsefälle 0.6 km, Ilsestein 0.1 km, Bismarckklippe
  1.6 km from the line; "Brockenblick"/"Sicht auf Brocken" 5 km aside drop out.
- **Ranking before the cut**: Wikidata/Wikipedia link 4, photo 2, name 1, then distance
  to the band line (or start), then OSM identity. Same order in the RPC, in
  `parsePlaces` and for Overpass (a separate bounded tier for linked records).
- **Names** (`placeNameMatch`): exact, then spelling (case, ä/ae/a, ß/ss, accents,
  hyphens/spaces, leading article, (Wasser)Fall/Fälle/Falls), then typo (1 edit from 6,
  2 from 12 characters). Exact and spelling matches count together, so "Rosstrappe"
  is ambiguous when a "Roßtrappe" elsewhere is in range. Same-name records describe
  one place when all lie within 300 m (1 km with the same Wikidata ID; different IDs
  never merge) → the categorized, best-known record, others as `aliasIds`; a
  non-exact match adds `nameMatch` and a limitation. 12 results = ambiguous.
  Fixes "Wilseder Berg" (2 nodes, 55 m, same Q-ID) and finds the Thale "Rosstrappe".
  Wikidata fallback accepts spelling variants of the grounded name too.
- **New kinds** `castle` (castle, ruins), `cave` (cave entrance), `gorge` (natural=gorge
  only — valleys are not gorges), `rock` (rock, cliff, bare rock, stone), `food`
  (restaurant, café, beer garden, staffed hut), `swimming` (bathing place, swimming
  area), `spring`. In `places.js`, `transform.py`, `extract.sh` (adds bathing places),
  SQL allow-list, Gemini tool enum and planner validation (minimal edits in
  `planner.js`/`gemini.js`: shared `PLACE_SEARCH_KINDS`).
- **Migration** `20261107120000_osm_places_ranking_v2.sql`: name key/edit/segment/
  prominence functions, generated `name_keys` column + GIN index, `osm_place_search`
  with optional corridor parameters, `osm_place_resolve` with optional `fuzzy`.
  Old 6/5-parameter calls keep working and exact resolution is unchanged.

## Checks

- Backend `npm test`: baseline on main 2172 tests / 9 failing. Branch: 2187 tests,
  same 9 failing; once a git-attestation test (`staging readiness V1`) failed under
  full-suite load, it passes alone 3/3 and touches no place code. `npm run build` ok.
- New `test/placeDiscovery.test.js` (15 tests) with real OSM records from the copy:
  Ilsenburg → Brocken corridor, Thale viewpoints ranking, Ilsestein ×5, Bismarckklippe,
  Brockenkinder, Wilseder Berg, Hexentanzplatz, Rosstrappe/Roßtrappe, Wilhelmsblick and
  Steinköpfe (stay ambiguous), new kinds, transform.py, SQL allow-list, planner flow.
- SQL dry run against the live database inside an aborted DO block (no change kept):
  name keys identical to JS for 14 names, segment distance identical, old-style call
  with defaults works; Roßtrappe → Rosstrappe, Ilsenstein → Ilsestein, Ilsefall →
  Ilsefälle, Bismarkklippe → Bismarckklippe, unknown name → empty; 0.1–0.6 s without
  the index. A dry run that included `DROP FUNCTION`/`ALTER TABLE` was declined by the
  tool, so that dry run used `pg_temp` copies.
- Not run: live planning (coordinator does it after merge), iOS (no app change).

## Remaining and next action

See the PR for the migration/refresh state. Order: migration → OSM refresh from this
branch (new kinds, Wikipedia tag) → merge backend. The daily refresh from `main`
reloads without the new kinds until this branch is merged. Open: `resolve_named_place`
still searches around the start only; one-way routes over ~30 km straight line are
only partly covered by one 20 km circle; places outside the three states need Agent 3.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
