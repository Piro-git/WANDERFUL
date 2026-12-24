# Hiking routing Phase 30 — short walking connections

Branch `codex/hiking-routing-phase30` continues Phase 29 at 9d62dea with main 4cabc8b incorporated. Backend and archive builder draft. No deployment, production configuration or database changes.

## Decisions

- Build the optional archive using `--loop-connectors` as described in scripts/osm-junctions/README.md. Keep the existing trail fork criteria. Only the automatic hiking loop ranking can use the added footway and step connections. No new street types, stop locations, network calls or provider overrides.
- Make the additional graph temporary. Skip its use for easy hikes, companions or explicit avoidances. A matching node ID can join ways at an interior vertex, never at an apparent crossing or by proximity. Limit each way to 120 m and the scored connection total to the smaller of 180 m and 4% of target distance. A qualifying loop using connectors gets one less ranking point. The optional links do not establish accessibility or guarantee a step-free route.
- Within the existing estimated length window, penalize proposals that repeat at least 40% of estimated graph length on already traversed edges. This counts subsequent traversals. It is a ranking hint, distinct from provider-based reverse overlap. No change to final route validation or fallback eligibility.

## Offline check

Rebuilt both archives from the same December 19 [BBBike Vienna](https://download.bbbike.org/osm/bbbike/Wien/) extract, © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Clip 16.25,48.22,16.42,48.34. Phase 29 anchor 48.277021,16.3336572, 5 km forest hike, no required stops. A footbridge with stairs joining an interior node illustrates why endpoints alone were insufficient. The archive grew from 283,135 to 337,877 compressed bytes across 14 tiles. Both returned 292 eligible forks.

First proposal changed from OSM nodes 434130902 and 11349162500 to 7054175309 and 4801795757. The previous pair had 81.1% measured reverse overlap in Phase 29. The new proposal received a positive topology rank. Easy difficulty, major-road exclusion and steep-climb avoidance each retained the original first pair. Wheelchair companion produced no automatic trail pair in either mode. These controls check selection only. This initial check used no routing credentials.

## Checks and next step

Node 22.22.3 build checked 618 files. Backend suite 2,744 passed, 18 skipped, one historical Phase 1 V2 committed-range whitespace failure. The checkpoint-to-HEAD diff-check output matched origin/main byte for byte. All 14 archive tests and 10 route acceptance tests passed. Research configuration and staged diff clean. No full main rerun or iOS build for this draft. Repeat at independent starts before enabling new archives.

## Vienna live follow-up on 21 December 2026

Reproduced the 292 forks and expected first pair on 271bb03. Same Phase 29 5 km forest loop at the public anchor above, local discovery and forest evidence, no AI or geocoding. The planner stopped after two authorized [Geoapify](https://www.geoapify.com/) calls, both HTTP 200. No third request. Offline replay verified identical routing requests and decisions.

- 7054175309 and 4801795757 returned 5,068 m. Rejected for essentially 100% reverse overlap despite the positive graph rank.
- 7054175335 and 2754306069 returned 6,446 m, 262 m ascent, 1,559 m reverse overlap (24.2%), 30.2–42.2% paved and an 826 m documented street run. Selected at the upper end of the allowed 4,000–6,500 m range. Phase 29 had no accepted Vienna loop. This result is still 28.9% long. The effect of connectors alone is not isolated.

Forest sensitivity check using the exact same measured paths and coverage rectangle. Assembling woodland polygons after clipping raw data to the junction box yielded 0/24 and 1/24 hits. Assembling from the full Vienna source yielded 24/24 and 20/24 respectively. Prefer the latter for this test. This is sampled mapped woodland, not canopy or surface verification. The planner kept the second proposal in both replays. Recheck earlier clipped forest estimates before using them as benchmarks.

36 focused backend tests passed. Follow-up changes are documentation only. No raw tracks, map data, secrets, deployments or new runtime changes.
