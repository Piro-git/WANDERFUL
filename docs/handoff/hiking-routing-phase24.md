# Hiking routing phase 24 — woodland departures and evidence

Branch `codex/hiking-routing-phase24` builds on Phase 23 at 205ccc0c. Main was 4cabc8bd. Backend only, draft, no deployment or database changes.

## Decisions

- Distinguish an open search near a named place from an explicit departure. Preserve user destinations and keep a suggested start separate. Ask the model to consider alternative multi-day gateways. This does not measure multiple itineraries.
- Keep `DYNAMIC_HIKING_STARTS` unset. Setting it to `enabled` allows optional Gemini woodland loop refinement with Geoapify and a configured junction archive. It tries one geocode and one nearby transport lookup within a shared 3.5 second budget, then ranks up to three named stops using proximity to mapped walking forks. Disabled, failed or ambiguous lookups suppress the unchecked proposal for this case. An area alone can still need clarification. No proof of connectivity, transport service, tree cover or access.
- An unconfirmed forest request now prevents a complete public quality assessment even when the model omits the wish. A positive measured share indicates some mapped woodland. It does not establish that the majority of a route runs through woods.

## Public Phase 24 trial

Local counters recorded 5 Gemini, 5 geocode, 7 places and 12 routing attempts including failures. No credentials or raw responses retained here. The trial preceded final defensive filtering and quality regression checks.

- Gemini treated Lüneburg as an area, proposed Tiergarten, preserved a fixed station and again suggested Ilsenburg to Thale for three days in the Harz. No new measured Harz itinerary comparison.
- Tiergarten also matched street names. The live stop lookup timed out. Replaying provider results with the local junction archive selected Rote Schleuse. Direct platform coordinates bypassed iOS name resolution. Real routing with a stub partial review produced 10.266 km for 12 km requested, 114 m ascent, 314 m reverse overlap, 2,417 m longest street section and about 79.5% paved. Pavement does not measure woodland. The city baseline timed out, so there is no paired result or evidence of improvement.
- Before enabling, verify the resolved stop on device and compare actual routes from alternative starts under identical budgets. Use mapped forest intersections, continuous street length, backtracking and requested distance. Preserve the user's fixed start. Repeat outside these regions.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)

## OSM coverage

Use provider search and routing on demand wherever supported. The optional local place importer currently defines Niedersachsen, Sachsen-Anhalt and Thüringen. These boundaries describe data inputs only. MapKit rendering, routing, POI search, junctions and woodland polygons have separate coverage. Treat gaps as unknown. Do not rely on unrestricted public Overpass capacity.

Expand with [regional extracts](https://download.geofabrik.de/) where demand and quality warrant it. The current junction refresh replaces its entire manifest. Before scaling, partition manifests by region, check freshness per snapshot, deduplicate borders and keep woodland polygons separate from forks. Monitor [provider credits](https://www.geoapify.com/pricing/) per plan. No planet import or paid tier enabled.

## Checks

Node 22.22.3 with locked dependencies. Build checked 613 files and the focused run passed 110 tests. Route acceptance passed 10 tests and research configuration passed. Final full suite had 2,730 passing, 18 skipped and one historical committed-range whitespace failure. The failing git diff check produced identical output on origin/main and the Phase 23 base. The staged diff is clean. No iOS checks or full main rerun for this backend draft.
