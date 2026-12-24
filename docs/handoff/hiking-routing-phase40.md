# Hiking routing Phase 40 — loops over a named place

Branch `codex/hiking-routing-phase40` continues Phase 39 at 634f269. Draft. No deployment, hosting, production setting or database change.

## Question

"Rundtour über den Brocken" names the place and wants a loop. openrouteservice joins start, place and start by the best way each time, so it walks the same way back. The route check rejects that. The earlier answer was to try up to three circuits over mapped forks near the place. With openrouteservice that worked for 9 of 50 wishes.

## Change

- **Another way back.** `loopReturns.js` takes the measured line, lays it over our walking network and finds the part of the loop that repeats most. For this part it looks for another way that avoids what the rest of the loop uses, prefers trails over roads, respects the path grade and comes close to the asked length. Without an asked length the loop may grow by up to half, or by 2 km on short walks.
- **One more request.** The router measures the stops alone first. Only when that loop is rejected for repeating or being too short, or is accepted but more than 15% repeated or 15% off the asked length, the second request sends the planned way as up to 21 internal points, as Phase 39 does. The better measured loop stays. If the second one fails, the first result stands, and the circuits over mapped forks remain as a fallback.
- **The place is still announced.** Only internal points stay silent. The highlight still says "Ziel erreicht".
- **Limits.** The checks for repeated way, length, grade and stops are unchanged. The detour check now compares the route with the straight lines between all requested points, so an asked 8 km loop to a rock 2 km away is no longer "too much detour".
- **Bent ways.** Where every connection of a stretch is bent, a junction on the planned way is sent instead of nothing. This also applies to loops without a place from Phase 39.
- **One place is enough.** When only one highlight of a loop is left after a correction, the planner measures it instead of stopping.
- Used only for hikes with openrouteservice and hosted map tiles (`DYNAMIC_HIKING_TERRAIN_ARCHIVE`). GraphHopper and Geoapify behave as before.

## Measurement (24 December 2026)

50 wishes over public places at 14 public starts in Germany, Austria, Luxembourg, Italy, Japan, New Zealand and Oregon, half of them with an asked length. Both versions run the complete loop router on openrouteservice with the same mapped forks near each place. Ways are judged on OpenStreetMap. "Good" means at most 20% walked twice and within 20% of an asked length.

| | Loop found | Good | Walked twice | Main roads | Signposted | Trails and tracks | Requests |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Before, 50 wishes | 9 | 7 | 16% | 3% | 52% | 60% | 2.4 |
| **Now, 50 wishes** | **46** | **40** | **9%** | **2%** | **53%** | **68%** | **1.9** |
| Before, the 20 at places added later | 7 | 6 | 14% | 3% | 44% | 59% | 2.0 |
| **Now, the same 20** | **18** | **15** | **10%** | **3%** | **37%** | **64%** | **1.9** |

The share columns cover only the loops found, so before and now describe different sets. The first 30 wishes were used to develop the method. The 20 others came afterwards. They already gave 18 loops and 15 good ones, then one change against main roads was made because of them (Okutama 33% to 3%), and all 50 were measured again.

Examples: Schierke–Brocken without a length 14.1 km, 15% twice; with 20 km 18.4 km, 10%. Ilsenburg–Ilsefälle 15 km: 14.2 km, 1%. Rotorua–Whakarewarewa 10 km: 9.9 km, 3%. Lecco–Pizzo d'Erna 15 km: 15.1 km, 6%.

Loops without a place, same code as Phase 39 except for bent ways: 10 km 13 instead of 11 of 14 good, 5 km and 15 km unchanged (9 and 11).

Planning takes 10 to 700 ms on the Mac with local tiles. Vienna is the slowest.

## Limits

- Four wishes stay without a loop: Timeloberg near Lüneburg and Queenstown Hill lie too far from a way the service knows. That is the older problem of places off the path.
- Weak loops remain where only one way leads up, such as Ben Lomond (39%), or near towns: Pittock Mansion 32%, Rosstrappe 27%, Bastei 8 km 26%, Hermannskogel 25%.
- Only the leg that repeats most is replaced. A loop over several places can still repeat elsewhere. Only two of the 50 wishes had two places.
- Not run through the full planner with Gemini, and not tested on an iPhone or with hosted tiles.
- "Before" is the Phase 39 router with openrouteservice. The app today still uses GraphHopper in production; that was not measured here.
- The provider may route differently later. The answers are from one day.

## Checks

- Node 22.22.3. Build: 632 files, no failure. `npm test`: 2,837 tests, 2,818 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main). Route acceptance 10/10. Research configuration check clean.
- New tests: another way home, no proposal without one, asked length, roads and grades, a place between two junctions, ways missing on the map, map areas read, one more request only, fallbacks, cancellation, which loop wins, and that only openrouteservice hikes use it. The tests found one real error: a loop that starts at the first node of the map tiles got no plan.
- About 280 openrouteservice requests in the free plan, with public start points. No Geoapify or Gemini request. The public Overpass and Wikidata services were overloaded, so the later places come from the Wikipedia place search.
- The app code did not change, so no iOS build was run.

## Next step

1. Host the map tiles and the backend for a test on the iPhone, after the owner agrees.
2. Offer a second loop over the same place as an alternative. Today variants of such loops are measured without a planned way back and mostly rejected.
3. The owner plans the Harz tour in Komoot itself for a comparison.
