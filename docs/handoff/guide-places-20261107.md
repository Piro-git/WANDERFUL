# Finding the right places (Agent 2) — 2026-11-07

- Task / branch: `claude/guide-places` (from `main` d118fd4)
- Status: ready for review; database migration not yet applied (tool declined)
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
- **Order-independent merge**: if the RPC rejects the new form (migration missing),
  the backend retries once in the previous form — exact names (6 = saturated), no
  SQL corridor; the parser still filters the corridor, ranks and merges same-place
  records. New kinds cannot be asked that way and stay rejected (no invented empty).

## Checks

- Backend `npm test`: baseline on main 2172 tests / 9 failing. Branch: 2188 tests,
  same 9 failing; additionally `staging readiness V1` (git commands with 8 s timeout)
  failed under full-suite load twice and passes alone 4/4; it touches no place code.
  `npm run build` ok.
- New `test/placeDiscovery.test.js` (16 tests) with real OSM records from the copy:
  Ilsenburg → Brocken corridor, Thale viewpoints ranking, Ilsestein ×5, Bismarckklippe,
  Brockenkinder, Wilseder Berg, Hexentanzplatz, Rosstrappe/Roßtrappe, Wilhelmsblick and
  Steinköpfe (stay ambiguous), new kinds, transform.py, SQL allow-list, planner flow.
- SQL dry run against the live database inside an aborted DO block (no change kept):
  name keys identical to JS for 14 names, segment distance identical, old-style call
  with defaults works; Roßtrappe → Rosstrappe, Ilsenstein → Ilsestein, Ilsefall →
  Ilsefälle, Bismarkklippe → Bismarckklippe, unknown name → empty; 0.1–0.6 s without
  the index. A dry run that included `DROP FUNCTION`/`ALTER TABLE` was declined by the
  tool, so that dry run used `pg_temp` copies.
- Supabase `apply_migration` for `osm_places_ranking_v2` was **declined** by the tool
  (as was the dry run with `DROP`/`ALTER`), so the database is unchanged. The OSM
  refresh workflow was therefore not started either (it was planned after the
  migration; without it the live RPC cannot query the new kinds).
- Size: only 38 named bathing places/swimming areas exist in the three states
  (Overpass count 2026-11-08); the other new kinds are already in the copy (castle/ruins
  1517, cave 165, rock/cliff/stone ~1400, spring 1250, food ~18.7k rows). The
  `name_keys` column + index add an estimated < 10 MB; DB today 103 MB of 500 MB.
- Not run: live planning (coordinator does it after merge), iOS (no app change).

## Remaining and next action

1. Owner applies `supabase/migrations/20261107120000_osm_places_ranking_v2.sql`
   (Supabase SQL editor or an approved `apply_migration`). Safe with the live backend.
   The `ALTER TABLE` rewrites the 107k-row table once (seconds, brief lock).
2. `gh workflow run osm-places-refresh.yml -R Piro-git/WANDERFUL --ref claude/guide-places`
   to load the new kinds and the Wikipedia tag; check rows and DB size.
3. Merge (works before or after 1/2 thanks to the fallback; full benefit after both).
   The daily refresh from `main` reloads without the new kinds until this is merged. Open: `resolve_named_place`
still searches around the start only; one-way routes over ~30 km straight line are
only partly covered by one 20 km circle; places outside the three states need Agent 3.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
