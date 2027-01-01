# Hiking phase 7 — automatic junction loops

Branch `codex/hiking-routing-phase7` from `origin/main` at `4cabc8b`. Local work, draft for review. No production changes. The other six drafts remain separate.

## Behavior

- An interactive schema 3 hiking client with structured intent can opt into a 2–20 km loop via `allowJunctionLoop`. The backend must support the new optional field before rolling out this client. Named stops and trails, mapped wish categories, strollers, wheelchairs and the capped verification lane retain their earlier flow. An empty model itinerary stays invalid.
- One bounded query around the start looks for forks on mapped walking trails. Sector sampling and density rank pairs. The real router, distance limits, snap checks, conditions and quality review still decide. At most three routing attempts leave two reservations for existing planner work. More than 10% measured repetition on the first attempt prompts another comparison if available.
- The two shaping nodes stay out of highlights. iOS checks the evidence, unique OSM node IDs, positions in traversal order within 100 m of the verified route, and empty stop and visit lists. Bike behavior and the provider flag are unchanged.
- The optional server setting `DYNAMIC_HIKING_JUNCTIONS_FILE` points to a trusted local Overpass JSON snapshot. Supply `osm3s.timestamp_osm_base` and versioned, timestamped trail ways with node lists, shared nodes and restriction nodes as in `createLoopJunctionLookup`. Limit 256 KiB, fewer than 6,000 elements, maximum age seven days. No data or automatic refresh is bundled. Missing, stale or invalid files fall through to the bounded public lookup. Without useful pairs the normal planner continues.

## Local measurements on 2026-12-17

Temporary merge of drafts 1–7. Public OpenStreetMap extracts (© OpenStreetMap contributors, ODbL, https://www.openstreetmap.org/copyright), local GraphHopper 10.2 foot graph with Skadi elevations. Two 5 km forest-loop requests, no supplied via points. Fixed structured intent and simulated quality review. Phase 6 woodland sampling used local OSM polygons at the usual 24 positions. These are small graph extracts and approximate map samples. They establish neither current access nor live provider performance.

| Start | Forks available | km | Street classes | Path, track or bridleway | Repeated | Woodland samples |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Am Tiergarten, Lüneburg | 232 | 4.68 | 20.8% | 79.2% | 0% | 19/24 |
| Schierke, Harz | 133 | 5.44 | 25.6% | 65.7% | 8.9% | 16/24 |

The wider Lüneburg extract initially produced 5.32 km with 20.9% repetition. Comparing a second pair removed it. A separate phase 6 one-point detour was rejected at both starts. The original loop survived. Preserve both nodes when optimizing that detour in the combined code. The street approach in Lüneburg still reaches roughly 557 m. The Harz case is a day loop. Named summit resolution and overnight staging are separate work.

## Checks

- Node 22 on branch and main with locked install, build, full tests, 10/10 route acceptance checks and research configuration verification. The existing committed-range whitespace gate flags three historical landing evidence files on both. The task diff passes whitespace checks. Branch 2,597 passed including all 9 new tests, main 2,588 passed. Each skipped 18 and failed only that gate.
- Temporary clean merge with phases 1–6, backend build and 552/552 selected tests covering routing, research, multiday, stays, guidance copy and fallback.
- iPhone 17 Pro simulator, unsigned Debug tests and generic simulator Release builds on branch and main. Both builds succeeded on both versions. Full unit suites had the same four Keychain and StoreKit failures and three skips. Branch also had one transcript timing failure. All 15 voice tests passed on rerun alongside 42 client tests and two temporary real geometry replays through the iOS validator (59/59). No temporary traces checked in. No UI suite run.
- No live key use, paid APIs, production deployment, UI changes or device walk. Public Overpass probes timed out or returned overload and replica database errors. Deployment still needs a reliable junction source, live openrouteservice and Gemini acceptance, and review of the rollout order.
