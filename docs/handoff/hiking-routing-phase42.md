# Hiking routing Phase 42 — comfortable days and a real choice of two trips

Branch `codex/hiking-routing-phase42`, stacked on Phase 41 (PR #143). Backend only, no Swift change. Not merged, nothing deployed.

## The owner's feedback (phone, 25 December 2026)

Three days from Ilsenburg to Thale gave two trips, about 60 km and 39 km. "60 km can be long for three days", and the 39 km trip passed only one highlight. Otherwise good and fast.

Repeated on the Mac: 58.5 km with five stops, and a "shorter" option of 34.6 km with none. The shorter option dropped every stop the user had not named, and the shortest path won.

## Changed

- **Comfortable first** (`tripComfort.js`): without a stated length, trips over several days are planned for at most 22 km a day, counting 100 m of ascent as 1 km (15.5 km for easy trips or with children, seniors or beginners; no limit for hard trips). Suggestions use 85 % of the earlier reach. If the measured trip is still too much, the planner measures up to two leaner ones. These are planning assumptions, not promises.
- **The famous sight as the longer option**: a comfortable trip can miss the best-known sight. That trip is offered second, labelled "longer".
- **A shorter option keeps its highlights**: one a day and at least two, never a bare connection.
- **A stated length is met better**: the measured winding of the paths corrects the next suggestion. "55 km" failed five times before and now gives 50.0 km.
- **Sights without the public map service** (`createArchivedSights`): known sights are confirmed from the local or published tiles first. In the Harz 20 of 20 match Overpass, in 0.2 s. Overpass is asked for the rest only when fewer than eight are confirmed.
- **Older bug, all regions**: after the search for current information the checked area shrank to the corridor of the main trip. Every option that ran elsewhere was then dropped. `mergeConditionSnapshots` now keeps the wider area. Such an option still says that this research covered another trip.

## Measured (openrouteservice, 26 December 2026)

Real Gemini, "3 Tage mit Freunden, Ilsenburg nach Thale", Overpass down, 18.8 s:

| Trip | Length | Ascent | Stops |
| --- | --- | --- | --- |
| Main | 46.5 km | 1,197 m | Schloss Ilsenburg, Schloss Wernigerode, Volkmarskeller, Großes Schloß, Teufelsmauer, Rosstrappe |
| Longer | 58.5 km | 1,606 m | Schloss Ilsenburg, Brocken, Königshütter Wasserfall, Baumannshöhle, Rosstrappe |

The model picks among several lists, so the main trip varies: 44.4, 49.1 and 46.5 km in three runs, always five or six stops. The first two of these ran before the area fix and did not offer the Brocken.

Scripted model, main / other option in km: Snowdonia 40.1 / 47.0, Lake District 40.8 / 49.0, Moselle 47.4 / 40.5, Palatinate 47.6 / 38.8, Saxon Switzerland 34.1 / 30.4, Nikko (2 days) 39.9 / 46.8, Lüneburg Heath (2 days) 33.0 / 37.6. Nikko still climbs 2,347 m.

## Checks

- `npm run build`: 634 files, no failure.
- `npm test`: 2,851 tests, 2,832 passed, 18 skipped, 1 failed. `Phase 1 V2 committed-range diff-check evidence` also fails on `main`.
- Route acceptance gate 10 of 10, research configuration check passed.
- The two new tests for the area bug fail without the fix.
- Not run: iOS tests (no Swift change) and the phone.

## Open

- The owner's judgement: 46 to 49 km with castles, cave and rocks first, the Brocken as the longer option. No trip over the Brocken is shorter than about 48.6 km.
- Villages for the nights still come from Overpass only. While it is down, stages have no place name.
- The local place tiles cover the Harz and Lüneburg. Elsewhere known sights still need Overpass.
- The tiles are from 20 December 2026 and expire on 27 December.
- Still untested on the phone: this version, a loop over the Brocken, a forest loop near Lüneburg.
