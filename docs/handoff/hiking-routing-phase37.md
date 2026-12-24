# Hiking routing Phase 37 — openrouteservice for tours, villages at the end of a day

Branch `codex/hiking-routing-phase37` continues Phase 36 at e473715. Draft. No deployment, hosting, production setting or database change.

## Why

The owner asked to compare Geoapify and openrouteservice on real routes before one of them is built in. They remembered better trails from openrouteservice. **They were right for tours from A to B.** For loops Geoapify still repeats less of the way.

## Comparison (24 December 2026)

50 cases with the same points for both services: 11 public test tours, the same 11 with our own trail points, and 28 loops of about 5 km in 14 places in Europe, Japan, New Zealand and the USA. Five of the 11 tours are in the Harz, the others in the Lüneburg Heath, Vianden, Lake Como, Rotorua (two) and Rathen. Both services were judged by the same OpenStreetMap data, not by their own way types. The Geoapify answers were saved from earlier phases; openrouteservice was asked with the owner's free key.

| | Big roads | Signposted trails | Paths and forest tracks | Walked twice |
| --- | --- | --- | --- | --- |
| 11 tours, Geoapify | 38% | 44% | 35% | 26.3 of 265 km |
| **11 tours, openrouteservice** | **6%** | **78%** | **61%** | **5.9 of 269 km** |
| Same tours with our trail points, Geoapify | 16% | 53% | 58% | 4.8 km |
| Same tours with our trail points, openrouteservice | 5% | 61% | 66% | 6.5 km |
| **28 loops, Geoapify** | 9% | 28% | 66% | **42.1 of 143 km** |
| 28 loops, openrouteservice | 4% | 38% | 67% | 58.5 of 141 km |

- On each of the 11 tours openrouteservice used fewer big roads. Example Lake Como: 79% against 6%. It was worse in one respect once: near Rathen it walked 27% of the way twice, Geoapify nothing.
- openrouteservice follows signposted trails on its own. Our extra trail points pull it off them, so it no longer gets any. One request per tour is enough.
- The turning points of our loops were chosen with Geoapify's costs in mind. Loops planned for openrouteservice could do better. Not tried.
- Three days in the Harz with one request to openrouteservice: 59.4 km, 4% big roads, 79% signposted, 3.4 km twice. Geoapify with our trail points: 59.9 km, 64% signposted, 2.1 km twice.

## What changed

- **Provider by route type.** `DYNAMIC_HIKING_LOOP_PROVIDER` may name another service for loops. Recommended: `DYNAMIC_HIKING_PROVIDER=openrouteservice` and `DYNAMIC_HIKING_LOOP_PROVIDER=geoapify`. Both defaults are unchanged, so nothing switches by itself.
- **State roads.** openrouteservice reports primary and trunk roads together. The adapter refused every route with one such segment: 8 of 50, in the Harz because of 69 m. They now count as `primary`. Construction still refuses the route.
- **Walking time.** openrouteservice assumes 5 km/h and ignores climbs. The server uses the DIN 33466 formula instead, and the guide says so.
- **Fallback.** When the language model fails, the planner now uses the trail step too (gap found in Phase 36). This matters with Geoapify.
- **Villages at the end of a day** (`stageTowns.js`). For hikes of 2 to 14 days one Overpass query looks for villages within 1.5 km of the route and close to an even share of the effort (100 m of ascent count as 1 km). At least one lodging has to be mapped within 1 km. Where no village fits, a named lodging within 500 m counts. The app ends the day there and shows the number of mapped lodgings and the distance off the route. The route itself does not change.

## Days with real map data

| Tour | Day 1 | Day 2 |
| --- | --- | --- |
| Harz, Ilsenburg–Thale, 3 days | Schierke, 21 lodgings, 190 m off | Rübeland, 5 |
| Saxon Switzerland, 3 days | Ostrau, 18, 810 m off | Hřensko, 10 |
| Lake District, 3 days | Longthwaite, 13 | none, even split |
| Snowdonia, 3 days | Pen-y-Pass youth hostel | Dolwyddelan, 2 |
| Nikko, 2 days | near Yutorelo Nikko, 9 | |
| Moselle, 3 days | Burgen, 4, 590 m off | Alken, 20 |

The Harz days are 19.6 km with 1,021 m up, 17.5 km with 396 m and 22.3 km with 789 m (openrouteservice). The Harz tour ran through the real planner with saved map and router answers. **The choice of the language model was simulated** (first suggestion).

## Limits

- The lookup is optional and has 4 s. In 14 tries one timed out. Then the app keeps its even split, as before.
- Lodgings are counted on the map. Free beds, prices and opening seasons are not checked. The app says so.
- The query sends points of the finished route, rounded to about 100 m, to the public Overpass server. That server already receives the places of a plan.
- Only the main route gets villages. Alternatives keep the even split.
- openrouteservice reports more ascent than Geoapify on the same path (Harz 2,206 against 1,633 m). Which one is right is open. The owner's Komoot plan of the same tour will show it. A higher ascent also makes the DIN time longer.
- Free quota of openrouteservice: 2,000 routes a day, 40 a minute, shared by all users of one key.

## Terms of openrouteservice

HeiGIT staff wrote on 12 October 2026 that [commercial use is allowed in the standard plan](https://ask.openrouteservice.org/t/8079). An earlier statement to the owner that it is not allowed was wrong. Settle before launch:

1. Results are licensed CC BY-SA 4.0. What does that mean for saved routes and GPX files?
2. The terms forbid sending personal data. Does a user's start point count?
3. Attribution text in the app.

## Checks

- Node 22.22.3 build: 630 files, no failure. `npm test`: 2,820 tests, 2,801 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main).
- New backend tests: eight for the villages, others for the provider by route type, state roads, walking time and the fallback.
- Route acceptance 10/10, research configuration check and `git diff --check` clean.
- iOS unit tests: 1,312 tests, 3 skipped, 3 failed. These are the same StoreKit tests as in Phases 33 to 36. Three new tests cover the split, malformed villages and saving; the client test covers decoding. Debug and Release simulator builds succeed.
- UI test `testStageOpensMapWithOptionalTrails`, extended with a village: passed 2 of 5 runs. The Mac was heavily loaded (load 12 to 26) and the simulator lost taps, each time at another step. The new texts were checked before the failing step in 4 of the 5 runs and were right. In the other run the card did not open. The unchanged Phase 36 version was not run for comparison.
- The stage list was looked at in a screenshot. Its footnote was black on green and is now white.
- About 65 requests to openrouteservice with the owner's key, within the free quota. No new Geoapify request.
- **Not run:** Gemini, the remaining UI tests, largest text size for the new lines, a physical iPhone.

## Order and open decisions

- **Deploy the backend before an app that sends `six_trip_stops` or `hiking_providers`.** `stageTowns` needs no new client feature: older apps ignore it.
- The stack conflicts with main (95be9a6) in `TrailMind/Views/Onboarding/OnboardingComponents.swift`. Merge main before any merge to main.

## Next step

1. Compare with the owner's Komoot plan of the Harz tour: length, ascent, way types, line.
2. Fix what that comparison shows.
3. Host the backend for a test on the iPhone, after the owner agrees.
