# Hiking routing Phase 39 — openrouteservice alone, loops held to the plan

Branch `codex/hiking-routing-phase39` continues Phase 38 at e4af17b. Draft. No deployment, hosting, production setting or database change.

## Question

The owner asked why the app should use two services and not only openrouteservice. Phase 37 recommended Geoapify for loops, because openrouteservice repeated more of the way there. The cause was ours: the two turns of a loop are chosen on our own walking network with Geoapify's costs. A router with other costs walks between them another way, often the one it came.

## Change

- **Points on the planned loop.** The planner knows the whole loop before the call. `walkingLoops` now returns `pins()`: points about every 500 m, at most 21. Each lies in the middle of a nearly straight connection, so there is nothing to turn into and no short stub at a junction. Bent connections get none, because the tiles hold no shape for them.
- **openrouteservice only.** `routing.js` sends the points along with the two turns. openrouteservice counts a request once whatever its points. Geoapify charges per point and still gets the turns only.
- **The checks stay the same.** The points are removed from the answer before the existing checks for turns, length, repeated way and difficulty.
- **Directions.** No internal turn or point is announced as "Ziel erreicht" any more, for openrouteservice and Geoapify. Straight on at such a point, the instruction before it simply continues.
- **Cities and long loops.** The planner used to give up when the network was dense or large. It now compares fewer turns there, still from every direction, and reads networks of up to 130,000 nodes.
- **Recommendation:** `DYNAMIC_HIKING_PROVIDER=openrouteservice`, `DYNAMIC_HIKING_LOOP_PROVIDER` empty. The default stays `graphhopper`. The Geoapify adapter stays as a switch, not as an automatic fallback.

## Measurement (24 December 2026)

14 public starts in Germany, Austria, Luxembourg, Italy, Japan, New Zealand and Oregon. Ways are judged on OpenStreetMap, not on the labels of the service. "Good" means within 20% of the asked length and at most 20% walked twice.

Same 16 loops of 5 km, with a first version whose points lay on junctions:

| | Walked twice | Main roads | Signposted | Good |
| --- | --- | --- | --- | --- |
| Geoapify, two turns | 16% | 6% | 26% | 10 |
| openrouteservice, two turns | 35% | 2% | 39% | 5 |
| **openrouteservice, points along the plan** | **16%** | **3%** | **32%** | **10** |

The final code, every loop the planner proposed:

| Asked | Loops | Pass our checks | Walked twice | Good |
| --- | --- | --- | --- | --- |
| 5 km | 39 | 36 | 13% | 25 |
| 10 km | 42 | 41 | 10% | 31 |
| 15 km | 39 | 36 | 11% | 31 |

At 10 km, openrouteservice with two turns only walked 31% twice on 36 loops of the previous planner.

What a user would get after up to three tries: a loop in 41 of 42 cases, 8 to 12% walked twice, 31 of 42 good. Weak ones remain: Takao, Thale, Lecco and Queenstown at 5 km, Portland, Okutama and Queenstown at 15 km. Okutama has no loop at 5 km.

Planned on our own network, without any router:

| Asked | Loops before | Loops now | Good before | Good now |
| --- | --- | --- | --- | --- |
| 10 km | 33 | 42 | 29 | 36 |
| 15 km | 24 | 39 | 18 | 31 |
| 20 km | 9 | 35 | 4 | 27 |

Also tried and left out: the round trip function of openrouteservice (7 of 42 good, the length misses by far), points only at junctions with a checked source (27% walked twice), and moving a turn to the start of a dead end (no clear gain).

## Limits

- Geoapify was compared on 5 km loops only. No new Geoapify request was made.
- The same places were used to develop and to measure.
- Loops through a named place, such as "Rundtour über den Brocken", get no points. Neither service has a plan of ours there. Not measured in this phase.
- Where our map tiles are not hosted or a region is missing, the planner estimates turns as before and sends no points.
- One service means one point of failure: 40 requests a minute and 2,000 a day in the free plan. A plan takes one to five of them.
- Turning a loop into directions was checked in the data, not on an iPhone.
- What CC BY-SA 4.0 means for saved routes and GPX files, and whether a start point is personal data, is still open.

## The owner's second Komoot screen

Way types of the imported Geoapify line, 59.8 km: Weg 37.6, Straße 8.3, Nebenstraße 5.2, Wanderweg 5.0, Bundesstraße 1.2, Bergwanderweg 0.8, Fußweg 0.1, unknown 1.7 km. About a quarter is road and a third is paved. It is still our line, not a tour planned by Komoot.

## Checks

- Node 22.22.3 build: 630 files, no failure. `npm test`: 2,824 tests, 2,805 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main). Route acceptance 10/10. Research configuration check clean.
- New tests: points lie on the planned way and never on bent connections, a dense street network still gives loops within 21 points, the circuit router hands the points over, openrouteservice gets them, Geoapify does not, instructions add up. The test for dense networks fails without the change.
- About 430 openrouteservice requests in the free plan, with public start points.
- The app code did not change, so no iOS build was run.

## Next step

1. Host the map tiles and the backend for a test on the iPhone, after the owner agrees.
2. Hold loops through a named place to a plan of ours as well.
3. The owner plans the Harz tour in Komoot itself for a comparison.
