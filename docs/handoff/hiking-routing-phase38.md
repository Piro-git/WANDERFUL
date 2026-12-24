# Hiking routing Phase 38 — ascent as in Komoot

Branch `codex/hiking-routing-phase38` continues Phase 37 at 5f8b52d. Draft. No deployment, hosting, production setting or database change.

## What the owner's Komoot screen showed (24 December 2026)

The owner opened the three-day Harz tour in Komoot. Name and length match our exported Geoapify file, so this is **our line imported into Komoot, not a route planned by Komoot**. It answers the question about ascent, not the question whether Komoot would choose better paths.

| Same line, 59.8 km | Ascent | Descent | Time |
| --- | --- | --- | --- |
| Komoot | 1,340 m | 1,430 m | 17:11 h |
| Geoapify before | 1,633 m | 1,720 m | 17.0 h |
| **Geoapify now** | **1,349 m** | **1,436 m** | 17.0 h |

## Cause

Both services read each point of the line from a coarse elevation model. Every small error on a slope counted as another climb. openrouteservice errs more: 4.7 m in the median on its Harz tour and about 120 m at the Rosstrappe, where the path runs along the cliff.

## Change

- `settleHeights` averages the heights over about 225 m of the way. Ascent and descent are the sums of what remains. The first and the last height stay. The window was chosen because it meets the Komoot value of this one tour.
- The averaged heights replace the raw ones on the line, so guide, elevation profile, days and saved routes add up to the same total.
- The walking time for openrouteservice uses the new ascent.
- The guide no longer states a height from openrouteservice at a stop. It said 238 m for the Rosstrappe, the model has about 360 m. Heights mapped in OpenStreetMap or Wikidata are still named.

## Check against a public elevation model

48 saved cases in the Harz, at Lake Como, in Luxembourg, the Lüneburg Heath, Saxony, Vienna, Oregon, Japan and Rotorua, as far as elevation tiles were at hand. Reference: the 30 m model of the public Tilezen tiles, averaged the same way. Geoapify seems to use nearly the same model, so its good result is no independent proof. Komoot is the only outside value.

| | Before | Now |
| --- | --- | --- |
| Tours, Geoapify | +23% | −3% |
| Tours, openrouteservice | +39% | +3%, single tours differ by 9% on average |
| Loops, Geoapify | +29% | −6% |
| Loops, openrouteservice | +54% | −5%, single loops differ by 11% on average |

The Harz tour of openrouteservice falls from 2,206 to 1,627 m. The reference has 1,462 m. The rest is mostly the error at the Rosstrappe, which no averaging removes.

## Days of the Harz tour with openrouteservice

| Day | | Length | Ascent |
| --- | --- | --- | --- |
| 1 | Ilsenburg–Schierke | 19.6 km | 906 m |
| 2 | Schierke–Rübeland | 17.5 km | 212 m |
| 3 | Rübeland–Thale | 22.3 km | 508 m |

These replace the values in the Phase 37 handoff (1,021, 396 and 789 m). The villages are the same.

## Limits

- One Komoot tour is the only outside comparison.
- By DIN 33466 the openrouteservice tour takes about 19.3 h. Komoot shows 17.2 h for the similar Geoapify line, so the formula is the more cautious one.
- Exact heights beside cliffs would need heights from another model for each route. Not built.
- GraphHopper keeps its own ascent.

## Checks

- Node 22.22.3 build: 630 files, no failure. `npm test`: 2,821 tests, 2,802 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main). Route acceptance 10/10. Research configuration check clean.
- One new test covers noise, real hills, both ends, repeated points and the date line.
- No request to Geoapify or openrouteservice. One public elevation tile and two Overpass queries.
- The app code did not change, so no iOS build was run.

## Next step

1. The owner plans the same six points in Komoot itself: Ilsenburg, Brocken, Königshütter Wasserfall, Baumannshöhle, Rosstrappe, Thale. Compare way types and line.
2. Host the backend for a test on the iPhone, after the owner agrees.
