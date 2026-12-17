# Hiking phase 9 — regional refresh and planner trials

Branch `codex/hiking-routing-phase9` on verified main `4cabc8b` plus the required Phase 8 draft `4d0ac31`. Review the delta against Phase 8. Draft only. No merge, provisioning, database write, production change or paid plan.

## Work

- Reuse the daily places extracts for an opt-in R2 Standard refresh on main. Offline integrity checks, a coverage and storage guard, anonymous HTTPS range probes and a final manifest check protect the switch. [Setup and recovery](../../scripts/osm-junctions/README.md). Hosting and scheduled publication are disabled pending an approved staging trial.
- Fixed an unsupported claim found in the trial. A model example promised the Brocken before routing. Hiking start suggestions now keep endpoints and use only a localized trip shape label when applicable. Explicit user wishes remain separate. No changes to the routing graph or Swift.
- Verified Geofabrik checksums for Niedersachsen, Sachsen-Anhalt and Thüringen, source time 2026-12-16 21:21:18 UTC. The full import took 156.56 s, peak resident memory about 1.41 GB. 4,874 tiles, 44,793,564 binary bytes and 406,129 index bytes. In-memory HTTP 206 replay read 108,787 and 41,359 tile bytes and no bytes on immediate repeat. A local archive with source notice remains outside Git in the original workspace output directory. It expires after seven days. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0.

## Public sample trials on 2026-12-17

Combined backend from the eight drafts plus this work. Live Gemini parsing and review, routing and place search powered by Geoapify. Only public examples. Local archive and fixed public loop starts. Overpass, Wikidata, public web research and the deployed places database were unavailable by design. These runs exercise backend paths under degraded conditions. No claims about current access, safety or regional coverage beyond the samples.

- Five-kilometre loops with two sourced junctions each and no invented stops. Lüneburg Tiergarten had 224 candidate forks, 5.148 km, 0% repeated geometry. Schierke had 131, 5.371 km, 14.4% repeated. The latter was rerun separately after the harness reached its shared request cap. Both passed route and model review. Street share was unknown. An independent check of 24 equal-distance samples against local OSM forest and wood polygons found 19 and 13 matches respectively. This is separate from the live response and cannot establish path width, noise or canopy.
- An open three-day Harz request suggested Ilsenburg to Thale. The initial explanation claimed the Brocken. The measured 50.627 km route via Elversstein, Bielsteinklippe and Prinzensicht stayed 8.21 km away at its nearest and got a partial review. The live intent retry dropped the claim. The final localized label was also checked by replaying the original suggestion.
- With the Brocken explicitly required, the degraded search returned a partial itinerary with the summit marked unchecked, 1.93 km away. A separate Geoapify name probe saturated six results without the exact summit. In a controlled rerun using the repository's places transformation and parser on local OSM data for just this name, node 26862634 resolved. The 63.20 km itinerary included the summit, Peterstein and Prinzensicht, passing within 15 m of the mapped summit. This used an injected lookup in the test harness. The junction archive has no place names. Neither trial verified overnight stays or individual stages.

## Validation and next steps

- Node 22 locked install, build, full backend tests with concurrency 2, ten route acceptance tests and research configuration check on branch and main. Branch passed 2,610 and main 2,588. Each had 18 skips and only the known historical whitespace failure in `stagingPhase1V2DiffCheckEvidence.test.js`. Task diff clean.
- Combined build and 565/565 selected tests across hiking, dynamic research, multiday, stays, variants, guide and fallback. Three builder tests and seven publisher tests passed. Workflow YAML parsed locally. No live R2, Actions, Xcode or device test.
- Verify named stops with a fresh regional places source before rollout. Test real hosted ranges, expiry, refresh and rollback in staging. Measure account usage and Actions minutes before enabling daily publication. No live openrouteservice result yet. Repeat the public samples when the one-use key is available.
