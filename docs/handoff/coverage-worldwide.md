# Worldwide route coverage

Branch `codex/coverage-worldwide` from `a2abc76c276ddd524484873ba692830cfad17d08`. Backend only, ready for draft review. The goal is to plan from the user's resolved location and explain gaps in the available evidence.

## Findings and changes

- **Place resolution.** The backend GraphHopper geocoder appended the device hint even to a qualified query, then used partial token overlap to score both the name and its qualifiers. Qualified queries now take precedence and each comma-delimited qualifier needs matching provider evidence. Country codes and English/German country names can confirm a match, and Latin accent folding preserves other scripts. An unknown or ambiguous place still needs clarification. The phone's schema-3 request supplies coordinates that its own geocoder already resolved. The backend replay exercises the backend geocoder separately.
- **Anchors.** The backend could accept a path that passed close to an anchor later even though its actual endpoint was farther away than the phone's 100 m limit. It now checks the first and last path points, keeps intermediate waypoint checks, and distinguishes an out-of-coverage area, a missing routable point and a missing connection without relaying provider text.
- **Highlights and wishes.** Without Geoapify, the backend queried the three-state copy abroad. With Geoapify, one answering category masked outages in other categories. The healthy regional copy still answers inside its footprint. Outside it, Geoapify and Wikidata run in parallel when configured and Overpass fills gaps. Without a key, Overpass and Wikidata run in parallel. Invalid or stale copy responses can fall through. Public OSM gets 8 s for primary and replica, the regional copy gets 3 s, Geoapify gets 4 s, Wikidata area reads get 8 s and Wikidata name resolution gets 9 s. These are bounds, with the planner's existing deadline and call limits still in force. Sources respect the one-way corridor and available UI-language labels. The wish check distinguishes a checked miss from a source outage.
- **Shape and nature.** A research loop needs a sourced stop under the current response contract. A loop outside the copy can use its existing lookup budget to find nearby viewpoints, peaks, rocks or landmarks when wish discovery yields no stops. If the planner then provides no itinerary, the backend can select a checked proposal from those source records and still run the usual GraphHopper, constraints, conditions and review checks. The existing trail and bike preferences still use measured path data. Data with no usable stop can still prevent a research loop. Wish distance and application stop ordering handle the date line.
- **Photos.** Photo eligibility starts with an exact Commons file or a linked Wikidata identity and still requires a place match and allowed license. In the Geoapify payloads checked offline, 4 of 16 Stubai records, 11 of 16 Yosemite records and 6 of 13 Glen Nevis records had either link. Those are eligible for a lookup only. The Harz fixture retained its licensed photo and other fixture routes safely omitted missing media.
- **Quality and errors.** The November 6 receipt reported a route discarded after an invalid review. The current baseline already has deterministic review fallback. This branch adds a visible limitation for it and marks unresolved wishes partial, including unavailable evidence. Schema 3 keeps its existing error codes and returns a specific message for each diagnosed coverage failure. The current phone client maps those codes to its own text. Mandatory grounded web research can still block the web-and-map request before routing when its provider fails.

## Before and after

The same 15 synthetic cases cover 12 places on six continents plus an unknown-place control. The replay uses real backend source selection, geocoder parsing, route validation, photo validation and wish/review logic with scripted provider payloads and selection. Geometry, distance and street share describe the synthetic paths only. The separately recorded November 8 source fixtures contain real named identities such as Glacier Point, Yosemite Falls, Steall Waterfall and Elferspitze. They include zero Stubai waterfalls from Wikidata. The new Stubai Overpass waterfall response in the replay is synthetic.

“Full” and “partial” describe the quality review. A dash means that stage did not run. All ten accepted branch paths pass the fixture endpoint check and have 0% street share by their scripted GraphHopper path tags.

| Place and activity | Geocoding | Highlights before → after | Routing before → after | Photo before → after | Review and wishes before → after |
| --- | --- | --- | --- | --- | --- |
| Ilsenburg, Harz hike loop | Resolved both | Copy 3 → 3 | Accepted → accepted | Licensed → licensed | Full, viewpoint kept |
| Stubai alpine hike loop | Resolved both | Copy 0 → Overpass 3, Geoapify disabled | No attempt → accepted | — → absent | — → full, waterfall reached |
| Yosemite Valley hike loop | Resolved both | Wikidata fixture 0 → Overpass 3 | No attempt → accepted | — → absent | — → full, waterfall reached |
| Lisbon riverside bike, one-way | Resolved both | Geoapify 1 → 1, waterfall source outage exposed | Accepted → accepted | Absent both | Partial, waterfall shown as missing → partial, waterfall unchecked |
| Lisbon city park hike loop | Resolved both | Geoapify 3 → 3 | Accepted → accepted | Absent both | Full, viewpoint kept |
| Kyoto hike, one-way | Low confidence → Japanese name and country resolved | — → Geoapify 1 | No attempt → accepted | — → absent | — → full, viewpoint reached |
| Kyoto bike loop | Resolved both | Geoapify 3 → 3 | Accepted → accepted | Absent both | Full, viewpoint kept |
| Cape Peninsula coastal hike loop | Resolved both | Copy 0 → Overpass 3, Geoapify disabled | No attempt → accepted | — → absent | — → full, viewpoint reached |
| Atacama desert bike, one-way | Resolved both | Geoapify 1 → 1 | Generic failure → no nearby routable point | — | — |
| Banff hike, one-way | Resolved both | Geoapify 1 → 1 | Accepted with start 122 m away → rejected | Absent → — | Full → — |
| Singapore tropical hike loop | Resolved both | 0 → 0, source outage identified | No attempt → source unavailable | — | — |
| Royal National Park, Bundeena hike loop | Resolved both | 0 → 0, source answered | No attempt → no usable mapped highlights | — | — |
| Rural Aysén hike loop | Resolved both | No waterfall → 3 mapped rock fixtures | No attempt → accepted | — → absent | — → partial, waterfall missing |
| Glen Nevis alpine hike loop | Resolved both | Wikidata fixture 0 → Overpass 3 | No attempt → accepted | — → absent | — → deterministic fallback after invalid reviewer output, waterfall reached |
| Unknown-place control | No results both | — | No provider call | — | — |

**Results.** Accepted fixtures 5/15 → 10/15, with six new accepts and one invalid baseline acceptance removed. Harz control matched across all stages. The November 6 live receipt remains historical. **Live calls used 2/8, both public Overpass reads for Stubai waterfalls within 6 km of Neustift.** The primary timed out before headers after 8 s and the replica did the same after 5.5 s. No data was inferred from either timeout. Owner-lane, Gemini and GraphHopper calls used 0. This checkout has no local backend environment. Live Gemini selection, real provider latency and quota, actual routes and photos, named-stop relevance at the new locations and native end-to-end behaviour remain unverified.

## Verification and reproduction

- Full backend suite on Node 22: 2,373 passed / 18 skipped on the base, 2,382 passed / 18 skipped on the branch. Zero failures. JavaScript build checked 571 files. Independent route acceptance checks passed 10/10.
- Existing route bench dry-run passed 50/50 before and after. The new case list passed 15/15. The offline outdoor-adventure quality harness passed 101/101 on both trees with zero false-claim or route-verification violations. Existing recorded-source, provider budget, circuit and licensing tests ran in the full suite.
- The generated configuration check and 60 synthetic release verifier cases plus stale-report recovery passed locally. GitHub Actions withheld a runner before checkout and reported a billing or spending-limit block on both the draft PR and its base. [Initial PR check](https://github.com/Piro-git/WANDERFUL/actions/runs/44626448303/job/135921443034)
- From repository root, extract the baseline and pass its `backend` directory to the current replay driver.

  ```sh
  base_dir=$(mktemp -d)
  git archive a2abc76c276ddd524484873ba692830cfad17d08 backend/src backend/package.json | tar -x -C "$base_dir"
  node backend/evaluation/routeQualityBench/coverageFixture.js "$base_dir/backend"
  node backend/evaluation/routeQualityBench/coverageFixture.js
  ```

## Owner decision

Keep the regional copy and measure provider availability before buying or importing anything. On an approved credentialed branch run, spend up to eight research requests on the same four cases before and after: Stubai waterfalls, Yosemite Valley, Lisbon riverside bike and Ilsenburg control. Reuse fixed anchors for planner comparison and separately check the phone's geocoder for the same prompts. Record per-kind failures, accepted routes, measured street share and whether named stops were reached.

- **Provider-first:** no extra database space. Geoapify lists 3,000 credits/day free and 10,000/day at USD 59/month. Public-source capacity and actual usage need measurement. [Geoapify pricing](https://www.geoapify.com/pricing/)
- **Selective versioned extracts:** the dated three-state table was 49 MB for 107,417 rows. Using roughly 0.45–0.60 kB per row, 25,000–100,000 extra rows would add about 12–60 MB per copy, plus refresh overlap and indexes. That can fit the USD 0 tier if measured headroom allows it. The dated all-Germany estimate was 300 MB per copy, or roughly 600 MB across two copies during refresh. [Supabase pricing](https://supabase.com/pricing)
- **Larger versioned catalog:** Supabase Pro starts at USD 25/month and includes 8 GB disk per project. One million similarly sized rows would take roughly 0.45–0.60 GB per copy, plus refresh overlap and indexes. Measure a bounded extract before sizing a global catalog. A larger places catalog would improve highlight data availability while GraphHopper routing and photo coverage would still depend on their providers. [Supabase pricing](https://supabase.com/pricing)

Continue from the published task branch and replay the checks above before changing it. The draft PR is for owner review.
