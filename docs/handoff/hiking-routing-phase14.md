# Hiking phase 14 — Harz multi-day trial, 2026-12-18

Local evaluation on `codex/hiking-routing-phase14`, based on Phase 13 `3727c31` including verified main `4cabc8b`. Continue on the fetched task branch. This receipt is the only change. No production settings, merge, deployment, paid tier or database changes.

## Public prompts and delivery

1. “Ich möchte mit ein paar Freunden im Harz wandern gehen. Kannst du uns eine Route für drei Tage vorschlagen?” Gemini proposed Ilsenburg and Thale again.
2. “Wir möchten drei Tage im Harz von Ilsenburg nach Thale wandern. Wir wollen unbedingt über den Brocken.” The intent included Brocken as the only named requirement. Both requests resolved to the same endpoints.

The local schema 3 endpoint returned HTTP 200 twice. Each run used three routing calls including two variant attempts and delivered two routes. All four passed the Swift client and PlannerViewModel checks with three stages. Backend times were 10.33 s and 9.76 s respectively, excluding parsing and MapKit. Response sizes were 175,264 and 276,050 bytes. Neither delivery hit the size cap. Times are individual observations.

| Prompt and stops between endpoints | Outcome | km | Ascent m | Reverse overlap | Geoapify street minimum | OSM road proximity | OSM woodland |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 · Elversstein, Bielsteinklippe, Teufelsmauer | Primary | 39.76 | 797 | 0.3% | 34.2% | 41.9% | 36.1% |
| 1 · No intermediate stops | Compact alternative | 30.92 | 354 | 0% | 73.2% | 73.8% | 10.2% |
| 1 · Bielsteinklippe, Teufelsmauer | Measured, omitted | 35.27 | 576 | 0.3% | 50.5% | 53.5% | 29.2% |
| 2 · Brocken, Prinzensicht | Primary, labeled compact | 59.98 | 1,627 | 16.2% | 41.7% | 44.4% | 41.9% |
| 2 · Brocken, Krockstein, Prinzensicht | Additional stop | 62.27 | 1,750 | 16.6% | 46.6% | 49.3% | 44.6% |
| 2 · Brocken, Blick über Neuwerk, Prinzensicht | Measured, omitted | 61.06 | 1,686 | 16.0% | 47.8% | 50.4% | 43.6% |
| 2 · Brocken only | Separate router control | 50.68 | 1,232 | 15.1% | 46.5% | 48.8% | 31.7% |

## Findings

- The open pair offers a real choice. Only 25% of the longer route runs within 40 m of the shorter route (33% in reverse). The compact option has 22.6 km explicitly classified as street and 93.2% paved surface. The router already measured a 35.27 km compromise. Replacing missing shares with measured street metres alone in the current effort heuristic would still rank the direct option first (about 57.1 vs 59.0 equivalent km). Prefer a material improvement in path composition over the last few kilometres when the length is flexible. Do not equate paved with roads.
- The two delivered summit paths pass within 15 m of mapped Brocken node 26862634. About 86% of the shorter route lies within 40 m of the longer one and 82% vice versa. Both retrace about 10 km counting both directions. The three stage distances for the shorter option are 16.1, 23.2 and 20.7 km. The separate summit-only control saves 9.31 km and 395 m of climb versus the shorter delivered route, with less mapped woodland. It did not receive a separate model review or full planner acceptance.
- Reproduced a suppression mechanism offline. The summit request included a suggested viewpoint in desiredFeatures with preferenceOrigin planner_suggestion. Explicit wishKinds contained peak. requestedWishKinds combines both sources. With Brocken pinned, variantCandidates also pins Prinzensicht through coverage. Omitting only the inferred viewpoint from the protected coverage admits the summit-only candidate. Against the delivered registry, preservesOnRouteWishes would also reject the control for that viewpoint. This establishes a sufficient blocker, without assuming which other model pins existed.
- The primary quality reviews both said complete with one generic unconfirmed wish. Both overnight searches reported unavailable with zero candidates. No verified lodging or daily destinations. The alternatives have no separate quality review. No live web or current conditions, field walk or Komoot track comparison.

## Method and checks

- Temporary test transport on the unsigned iPhone 17 Pro simulator. Gemini parsing, Swift remote decoder, PlannerViewModel, MapKit, Swift request, local endpoint with fixture authorization, production planner and dependency composition, live Geoapify places and hiking routes, Gemini selection and review, Swift response validation and stage balancing. Local Phase 9 and 10 archives. External fetches restricted to Gemini and Geoapify, with other public sources unavailable. No public backend deployment or production auth test. Counted 10 Gemini requests (four preliminary HTTP 400 responses before correcting local credential loading, six successful), six Geoapify places calls and seven routing calls including one control. No keys, route geometries or private payloads committed.
- Geoapify road_class and surface intervals were checked for valid disjoint bounds and weighted by great-circle segment length. Unclassified edges contribute to total distance only. Every path lacked full road classification, so routeCharacter returned unknown for street share. Reverse overlap uses reverse_arc_length_v2. Pair similarity uses pathOverlap at 40 m.
- Independent map check on the checksum-verified [Geofabrik Sachsen-Anhalt extract](https://download.geofabrik.de/europe/germany/sachsen-anhalt.html), source 2026-12-17 21:20:51 UTC, clipped to the corridor. Projected each traversal to UTM 32N and intersected each edge with the union of mapped forest and wood polygons. Compared samples no more than 8 m apart to OSM segments within 6 m and 30° in either direction, leaving competing groups within 2 m unresolved. Narrowing to 4 m and 20° changed road estimates by less than 0.2 percentage points. Street classes include service roads. Parallel footways, missing map data or clipped polygons can affect estimates. These do not establish conditions, scenic quality, access or safety. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. [Powered by Geoapify](https://www.geoapify.com/).
- Node 22.22.3 locked install and build passed. All 43 hikingTrip and routeVariants tests, 10 route acceptance tests and research configuration check passed. Simulator Debug test build and temporary two-prompt trial passed. Removed temporary transport. No full suites, UI or Release rebuild for this evaluation-only change.

## Next

Separate user requirements and explicit wishes from planner suggestions at candidate generation and final coverage filtering. Retain all named requirements, hard constraints and honest coverage. Test conservative bounds for incomplete way details and compare alternatives on their actual path differences before changing thresholds. Recheck both prompts and a request that explicitly requires a viewpoint.
