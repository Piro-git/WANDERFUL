# Hiking phase 11 — finding a concrete loop start

Branch `codex/hiking-routing-phase11` from main `4cabc8b` plus the Phase 10 draft through `d9e1b91`. Review against Phase 10. Draft only. No deployment, database changes, provider keys or paid plan.

## Decisions

- For hiking loops, the iOS location resolver can use an identified park or woodland as a search center. It searches Apple hiking and parking POIs within 2.4 km, with at most one regional text fallback and two walking checks. Only a single matching named entry with a short walking connection and consistent locality may replace the area automatically. Other viable starts need confirmation. Missing evidence leads to a specific start question. Concrete selections and pinned or device starts bypass this step. Broad regions still require clarification.
- Walking directions are only a connectivity check to the place label. They cannot establish forest coverage, legality, parking availability, accessibility or that the final route visits the area. The planner uses the selected coordinate and its existing real route checks. MapKit coverage, localized names, area-label placement, network availability and the existing 15-second geocoding deadline limit discovery. A concrete town already suggested by the model stays a town.
- No new UI, backend API, storage or credentials. Only the existing Apple search path gains nearby POI and pedestrian directions requests for public place coordinates. The prompt stays out of these extra requests.

## Public trials on 2026-12-17

- Live macOS MapKit harness using the three Swift services and minimal model definitions. Both “Tiergarten, Lüneburg” and “Tiergarten Lüneburg” returned a place label in Deutsch Evern and a confirmable Waldparkplatz at Rote Schleuse in Lüneburg. Independent Apple walking probe about 905 m. “Tiergarten, Berlin” and “Nationalpark Harz” required a specific start. Schierke resolved as a town. This isolates geocoding from the AI's choice of query.
- Checked the Geofabrik Niedersachsen extract MD5, source timestamp 2026-12-16 21:21:18 UTC. The public parking result is about 5 m from a mapped parking boundary vertex and 8 m from a dirt track node. The local Phase 9 archive returned 243 qualifying junctions for a 5 km loop. The draft and a local combined merge of Phases 1–11 each proposed the same three pairs.
- An independent offline shortest-path probe on shared OSM node IDs found a 4.92 km circuit via nodes 921145368 and 961406944, with no repeated edges, about 1.50 km of path, 3.36 km of track and 65 m of service road. Start snapped about 8 m to node 304921033. The probe excluded barriers, conditional access and explicit restrictions. This is diagnostic evidence for one pair, not a Wanderful routing response or a field check. No geometry or extracts committed. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0.

## Validation

- Node 22 on main, branch and the combined merge with locked dependencies, build, full tests with concurrency 2, ten route acceptance tests and research configuration checks. Main passed 2,588, branch passed 2,620 and the combined merge passed 2,690. Each skipped 18 and failed only the known historical whitespace assertion in stagingPhase1V2DiffCheckEvidence.test.js. Task diff clean.
- Unsigned iPhone 17 Pro simulator Debug and Release builds passed on main and branch. Full unit suites ran 1,277 and 1,289 tests respectively, each with three skipped and the same four Keychain and StoreKit failures. All ten new resolver tests and the new planner handoff test passed. Both German clarification and offline continuation UI tests passed on branch and main using existing fixtures. No combined iOS build, full UI suite or physical device test.

## Next

Validate the whole flow with the live parser and router, checking the actual start query and first kilometre on a phone. Keep the optional OSM archive disabled in production pending review.
