# Hiking phase 23 — public prompt trial, 2026-12-21

Documentation only on `codex/hiking-routing-phase23` from Phase 22 253e5b3 with main 4cabc8b. One trial per prompt, no deployment, production configuration changes or merge.

## Method

Live Gemini 3.8 Flash intent parsing, local schema 3 validation, public interactive dependency composition, dynamic planner, actual mapped research, Geoapify hiking geometry, automatic candidate checks and Gemini quality review. Geoapify city geocoding in Germany for these examples substituted for MapKit. Used the Phase 9 junction and Phase 10 place archives, the multi-day prompt marker for Harz and junction-loop permission for Lüneburg. No preset highlight IDs. The single missing-place prompt was parsed before adding Schierke. These fixtures exercise different branches of the planner. They cannot exercise all 22 phases in one run.

The primary harness allowed Gemini interactions plus Geoapify geocoding, places and routing only. Public mode disables initial web grounding. Other sources including live Overpass, Wikidata and current information were unavailable to the planner. Separate public OSM woodland check for Lüneburg returned HTTP 502, unusable HTML from the replica and HTTP 414/502 on GET attempts. No measured forest percentage. No iOS, app handoff, overnight validation, physical walk, production HTTP or direct Komoot comparison. No paid upgrade or billing inspection. Counted 12 Gemini, 4 geocoding, 11 places and 13 routing calls. No keys, raw provider data or paths committed.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Paved bounds count unclassified surfaces at each extreme. Reverse overlap includes both directions. Street runs are continuous classified segments, not evidence of motor traffic or absence of sidewalks.

## Observations

| Public prompt | Distance / ascent | Paved | Reverse overlap | Longest classified street |
| --- | --- | --- | --- | --- |
| Ich möchte mit Freunden drei Tage im Harz wandern. | 36.286 km / 671 m | 61.9–66.6% | 1,737 m | 9,553 m |
| Mach mir eine schöne 12-km-Waldwanderung bei Lüneburg. | 11.004 km / 117 m | 49.3% | 538 m | 1,423 m |
| Ich möchte eine anspruchsvolle Wanderung mit tollen Aussichtspunkten ab Schierke im Harz. | 11.394 km / 450 m | 11.4–12.1% | 1,999 m | 99 m |

- Harz. Gemini suggested Ilsenburg to Thale, selected Agnesberg, Astberg and Großvaterfelsen. Dullenturm was a nearby suggestion. The guide put Astberg about 84 m off the line. The first 9.55 km were classified as streets. The 37.098 km comparison had more reverse overlap and no clear surface gain. A 38.287 km trial had less pavement but 3.403 km of overlap. The original survived review. The overnight search was unavailable and the result does not establish a viable three-day itinerary.
- Lüneburg. The intended length was missed by 996 m. The application chose a junction loop from the city geocode and Gemini reviewed it. No visible stops. The guide explicitly left woodland unverified, yet the quality decision was complete with no remaining wishes. In quality.js publicQualityReview only includes unchecked wishes when the reviewer lists remaining wishes or review is unavailable. The raw decision should not be read as proof of woodland.
- “Ich möchte eine anspruchsvolle Wanderung mit tollen Aussichtspunkten.” returned hard difficulty and viewpoint preference with no start or destination. No location was fabricated. With the Schierke clarification, the router rejected excessive backtracking, Gemini revised a subsequent 11.248 km option with 4.529 km reverse overlap, and the final loop included Kleiner Winterberg, Wurmberg and Große Wurmbergklippe. One mapped viewpoint was about 2 m from the path. No confirmation of actual views or subjective difficulty. All three final reviews returned complete.
- Next prioritize honest handling of unverified core preferences, compare city starts with explicit forest access points when appropriate and test alternative start/end pairs for regional requests before accepting long urban approaches. Repeat across prompts and regions before generalizing.

## Checks

Node 22.22.3, 94 focused tests (hikingTrip, hikingQuality, routeVariants and applicationFallback), 10 route acceptance tests and research configuration passed. No source edits. Full suite, fresh main comparison, build and iOS checks were not repeated for this report.
