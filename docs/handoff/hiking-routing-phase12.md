# Hiking phase 12 — combined planning trial

Local integration draft `codex/hiking-routing-phase12` from verified main `4cabc8b`. All eleven published phase branches merged locally in order through `cc92e0b`. Review the Phase 12 fixes against that commit. The whole PR includes the prior drafts. No main merge, production settings, hosting or database changes.

## End-to-end scope

- Six public German prompts on 2026-12-18. Live Gemini parsing, the Swift remote response decoder and PlannerViewModel, live MapKit on the iPhone 17 Pro simulator, Swift schema 3 requests, local backend request validation, dependency composition and planner, live Geoapify places and hiking routes, Gemini selection where applicable and quality review. Application-selected loops use sourced junctions. Geoapify attribution at [Powered by Geoapify](https://www.geoapify.com/).
- A temporary test transport passed JSON between simulator and Node. Only a fixture session was used. Replayed results through the client validator and normal route eligibility checks. This bypasses HTTP delivery, production authentication and UI entry. The test selected Rote Schleuse for the park question and the Wernigerode summit for the ambiguous Brocken. No device walk or comparison to an actual Komoot track.
- Used the local Phase 9 junction and Phase 10 name archives. No deployed places database, live Overpass, Wikidata, public web search or R2. Current information unavailable. No lodging or individual daily destinations verified. No paid plan enabled. No credentials, private logs, provider payloads or geometries in Git.

## Observations

| Prompt | Primary km | Climb m | Mapped woodland | Reverse overlap |
| --- | ---: | ---: | ---: | ---: |
| Ich möchte eine 5 km lange Rundwanderung durch den Tiergarten in Lüneburg machen, möglichst auf kleinen Waldwegen und wenig Asphalt. | 4.36 | 57 | 82% | 5.7% |
| Plane mir eine 5 km Rundwanderung ab dem Waldparkplatz Rote Schleuse in Lüneburg auf Waldwegen. | 4.36 | 57 | 82% | 5.7% |
| Ich möchte eine 5 km Rundwanderung ab Schierke im Harz mit möglichst vielen Waldwegen. | 5.10 | 121 | 80% | 26.0% |
| Ich möchte mit ein paar Freunden im Harz wandern gehen. Kannst du uns eine Route für drei Tage vorschlagen? | 39.82 | 813 | 40% | 0.6% |
| Wir möchten drei Tage im Harz von Ilsenburg nach Thale wandern. Wir wollen unbedingt über den Brocken. | 62.27 | 1,750 | 50% | 16.6% |
| Wanderung von Ilsenburg auf den Brocken über die Ilsefälle. | 15.26 | 944 | 30% | 4.2% |

- Both Lüneburg prompts now reach the same Waldparkplatz. The original unrestricted search offered Rote Straße, several kilometres away, for the explicit car park query. German parking nouns at the start of hiking loop queries now constrain the existing MapKit request to parking POIs. This can leave an unclassified parking site unresolved.
- The previous three Schierke pairs all pointed east. The 4.70 km result had 39.9% reverse overlap, 53.2% paving and 20% mapped woodland. After keeping the best pair, try pairs whose two turns are at least 16% of target distance from earlier turns, then retain the one-distinct-turn fallback at 9%. These are heuristics. The new proposal used the same three routing calls, had 12.3% paving and still retraced over a quarter of its length. Woodland was measured afterwards, never supplied to ranking.
- Gemini suggested Ilsenburg to Thale via Elversstein, Bielsteinklippe and Großvaterfelsen. Swift geometry stages were 11.6, 13.8 and 14.5 km. A Geoapify control with the same endpoints and no intermediate stops measured 30.92 km, 354 m climb and 10% mapped woodland. The open request missed the summit by 8.2 km. It was never required.
- With Brocken required, the route included the mapped summit, Krockstein and Prinzensicht. Swift stages were 17.3, 23.2 and 21.9 km. A summit-only intermediate stop measured 50.68 km, 1,232 m climb and 33% mapped woodland. The extra stops add about 11.6 km and 517 m climb. The path passed within 15 m of the OSM peak. Both multi-day reviews and the explicit parking run had an unresolved wish despite a complete decision. The separate waterfall route passed within 7 m of the mapped Ilsefälle.
- Independent estimates from checksum-verified Geofabrik extracts for Niedersachsen and Sachsen-Anhalt dated 2026-12-16. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. Intersect each route segment with the union of mapped wood and forest polygons in a local metric projection. Repeated traversals count each time. Reverse overlap uses the backend reverse arc metric counting both directions. Mapped areas can be incomplete and do not establish shade, access, safety or attractiveness.
- Geoapify lacked complete road class coverage. A separate local proximity check sampled each route edge at intervals up to 8 m, matching nearby OSM segments within 6 m and 30° in either direction, leaving competing groups within 2 m unresolved. Lüneburg matched 99% path, track or bridleway. Schierke rose from 40% to 84% in those classes. About 42% of the open trip and 40% of the summit trip aligned with road classes including service roads. These proxies can confuse parallel sidewalks and roads. Never present them as verified road shares.

## Verification

- Node 22.22.3 on current main and combined branch. Locked install with scripts disabled, build, full backend tests with concurrency two, all 10 route acceptance tests and research configuration check. Main passed 2,588 and branch passed 2,691. Each skipped 18 and failed only the historical whitespace gate in stagingPhase1V2DiffCheckEvidence.test.js. Task diff clean.
- Combined branch unsigned iPhone 17 Pro simulator Debug and Release builds passed. All 143 selected tests passed including the temporary six-prompt replay. The full suite was run separately with the temporary transport removed.
- Combined 1,299 unit tests including the new MapKit checks. Three skips and exactly the four unsigned Keychain and StoreKit failures seen on the same main revision during Phase 11. Both targeted UI tests for German clarification and offline continuation passed. The main iOS baseline was reused. No full UI suite or signed device test.

- Bounded public trial counted 16 Gemini and 42 Geoapify calls including controls and reruns. No openrouteservice call. No local key was found and protected input expired. An identical-waypoint comparison with openrouteservice remains open.

## Next

- Evaluate the additional distance, ascent, road exposure and retracing before recommending multi-day stops. Compare a compact route preserving all named requirements with a longer highlight route. Keep unchecked wishes and overnights visible.
- Review the integrated stack, archive hosting, provider selection, costs and release gates separately. Do not infer production readiness from a local replay.
