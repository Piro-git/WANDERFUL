# Hiking phases 1–6 · Lüneburg and Harz · 2026-12-17

Branch `codex/hiking-routing-field-test` from main `4cabc8b`. Local test report, ready for review. No app, production, database or provider configuration changes. The test checkout combined drafts 1 through 6 in order (`a8ec8cd`, `48d952f`, `66c836b`, `cb5a40d`, `6e4fc29`, `4acc624`). This documentation branch contains no integration merge.

## What was tested

Local Node 22 backend with real Gemini intent parsing, tool selection and review, public place sources, dynamic planning and live provider adapters. Public examples only. Recreated the schema 3 iOS request, including the German multi-day suffix for both reported Harz plans. Used public test coordinates or Geoapify search results in place of iPhone geocoding. The first proposed regional endpoints were accepted for the open request. The public planning configuration skips the initial web search. These are individual runs, not an evaluation of all prompts, trail access, safety, lodging or Komoot.

### Tiergarten

“Ich möchte in Lüneburg eine Runde durch den Tiergarten wandern, ungefähr 5 km, am liebsten kleine Waldwege und möglichst wenig Straße.”

The first geocoder result was the street Am Tiergarten (53.207973, 10.422792). With this start all three live plans selected Loreley and returned no acceptable loop. The app rejected excessive backtracking. The nearby path lookup failed. With an experimental local OSM lookup, three openrouteservice attempts still failed. A sparse highlight list and junctions clustered near one highlight did not define a usable circuit.

Fixed-waypoint controls from the same start, using the combined route evaluator. Distances are provider kilometres. Percentages count both traversals of coincident opposite-direction arcs. The last two controls used additional mapped positions selected outside the app with a temporary local GraphHopper 10.2 foot graph, fresh OSM extracts and Skadi elevation. They are examples of feasible geometry, not automatic results. The exploratory search tried 63 pairs in each layout, without a uniqueness guarantee.

| Intermediate OSM nodes in order | openrouteservice | GraphHopper | Geoapify |
| --- | --- | --- | --- |
| 314684305 (Loreley) | rejected, 100% | rejected, 100% | rejected, 76.1% |
| 304921046, 294262521 | 5.07 / 0.0% | 4.93 / 7.2% | 4.92 / 0.0% |
| 305480635, 314684305, 294262521 | 6.04 / 0.7% | 5.82 / 0.8% | 5.83 / 15.9% |

The accepted openrouteservice 5.07 km control had 49 m climb and 22.2% classified as street. In an independent local polygon check, 19 of 24 distance samples intersected mapped woods. The live Overpass forest lookup did not produce a usable estimate. Complete polygons within a small extract can miss large areas crossing its boundary. The local trail layer returned 48 line pieces with 460 vertices for this control. Swift accepted all 48. A separate path test from OSM node 961407063 via 862858607 to 862858606 passed on all three providers at about 220 m.

### Harz

“Ich möchte mit ein paar Freunden in den Harz wandern gehen. Kannst du mir eine schöne Route für 3 Tage vorschlagen?”

Gemini suggested Ilsenburg to Thale. With the city results (51.8667349, 10.6831785 to 51.7527606, 11.037722), openrouteservice returned 39.83 km with 1,290 m ascent and 0.7% reverse arcs via Elversstein, Bielsteinklippe and Großvaterfelsen. Swift split the continuous geometry into 11.03, 14.37 and 14.50 km, with 650, 331 and 310 m ascent. These distances use the polyline. The live stay lookup lacked coverage. The review returned complete alongside an unconfirmed-wishes message. No overnight stop was verified.

“Ich möchte mit Freunden drei Tage von Ilsenburg über die Ilsefälle und den Brocken nach Schierke wandern. Am liebsten auf Waldwegen.”

Gemini correctly extracted both mandatory names. With the benchmark endpoints (51.8668, 10.6787 to 51.7663, 10.6668), the live openrouteservice plan returned a partial match of 21.28 km via Bäumlersklippe, Ilsefälle and Landmannsklippe. The line missed the summit by 2.78 km at its closest. The guide flagged the unresolved Brocken. A separate Geoapify diagnostic for the name returned six partial matches and no exact summit. Six hits saturate the resolver. A peak-only probe also missed it. OSM contains multiple Brocken identities, including the peak and rail stops.

A second Gemini run with experimental local map discovery supplied the actual peak and waterfall as category matches. Both survived in a 20.03 km route. This run also had a failed local access check. The fixed control below removes model variability by routing the same public waypoints on every provider. It uses the two benchmark stops from `backend/evaluation/engineBench/cases.json` (1250209992 then 26862634).

| Fixed Harz control | km | Reverse arcs | Closest approach to falls / peak |
| --- | --- | --- | --- |
| openrouteservice | 20.02 | 0.06% | 7 m / 14 m |
| GraphHopper | 20.18 | 0.06% | 14 m / 14 m |
| Geoapify | 24.21 | 34.12% | 14 m / 14 m |

All three passed the shared checks. The GraphHopper hosted adapter received HTTP 400 before retrying successfully on its standard profile. Incomplete Geoapify class intervals did not support comparing street share. The live Harz guide had no usable woodland estimate or supplementary trail lines. No production fallback to local extracts exists.

## Checks and next steps

- Combined backend `npm ci --ignore-scripts` and `npm run build` passed. `npm test -- --test-concurrency=2 --test-reporter=tap` passed 2,658, skipped 18 and failed only the known historical diff check in `stagingPhase1V2DiffCheckEvidence.test.js`. Three old landing evidence files contain trailing whitespace. Diff check from main passed.
- Root `node --test backend/quality-gates/routeAcceptance.test.js` passed 10/10 and `node backend/scripts/configure-research-app.js --check` passed.
- Xcode 26.5 Debug build-for-testing passed for iPhone 17 Pro simulator. Ran the actual Swift staging and trail-line checks on the returned paths in a separate native harness with no stay input. No simulator UI run, Release build or physical-device test in this evaluation.
- Fetch this branch and the six draft heads before repeating. Prioritize a small supply of mapped junctions spread around the start, an exact named-peak lookup with category and region evidence, and an explicit choice when a mandatory highlight cannot be resolved. Preserve the existing rejection thresholds. Treat stage division and overnight planning as separate results.

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). [openrouteservice](https://openrouteservice.org/) by HeiGIT, [GraphHopper](https://www.graphhopper.com/), [Powered by Geoapify](https://www.geoapify.com/). Local terrain control used [Mapzen elevation tiles](https://registry.opendata.aws/terrain-tiles/).
