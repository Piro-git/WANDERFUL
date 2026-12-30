# Hiking routing Phase 47 — Away from the roads, and the picture path is back

Branch `codex/hiking-routing-phase47`, stacked on Phase 46 (PR #148). Map tiles, backend and app. Not merged, nothing deployed.

## What was missing (owner, second phone test, 30 December 2026)

- "Von hier starten" still ran along streets a lot. The owner was right: 18 % of the 13.1 km loop lay within 25 m of a main road and 11 % on or beside town streets, while the app called it "Pfad". Cycle paths beside main roads counted as quiet paths.
- The winding path with photo cards ("Unterwegs") was gone for loops without stops. Phase 46 had put a plain list there.
- The Brocken loop is "super genau wie sie sein soll" and must not change.

## Changed

**Walking tiles** (`build_terrain.py`, `publish.py`, `junctionArchive.js`)
- `walks.json` is now schema 8 with one more column: the share of each connection beside traffic. 25 m around tertiary roads and larger, 60 m around motorways and trunk roads. Tunnels and roads closed to the public do not count.
- The backend still reads schemas 5 and 6. Without the column only the road itself counts as traffic.

**Planning** (`walkingLoops.js`, `trailways.js`, `loopReturns.js`, `openStart.js`)
- A way beside traffic is worth no more than the road. Streets in town are slightly less liked than before.
- When the best loops walk more than 5 % twice, a second try avoids the ways already walked and holds the new way with extra pins.

**App** (`RouteTrailView.swift`, `RouteDetailInsights.swift`, `RouteCardStopPhoto.swift`)
- "Unterwegs" shows the stops and the highlights (woods, water, places) on the winding path in walking order, also without any stop. At most eight cards, at least three of them highlights when there are that many.
- A card shows the place's own photo, else a photo taken within 250 m of that part marked "In der Nähe", else a drawing. Tapping opens the map there.
- The plain list of Phase 46 (`RouteHighlightsView.swift`) is merged into it.
- Photos of cemeteries and places of remembrance are no longer used as scenery.

**Order of delivery:** the backend first, then the new walking tiles, then the app. A backend before this phase cannot read schema 8. The app sends nothing new.

## Measured (30 December 2026)

Planned on the maps only, mean of 21 starts, 13 km wished:

| | Before | Now |
| --- | --- | --- |
| In the woods | 51 % | 57 % |
| On trails | 64 % | 68 % |
| Beside traffic | 17 % | 7 % |
| On streets | 11 % | 10 % |
| Walked twice | 3 % | 2 % |

Real openrouteservice routes without a model, share within 25 m of main roads:

| Start | Before | Now |
| --- | --- | --- |
| Owner's start | 18 % | 8 % |
| Lüneburg centre | 13 % | 5 % |
| Lüneburg university | 16 % | 5 % |
| Göttingen | 7 % | 3 % |
| Hameln | 32 % | 9 % |
| Wolfsburg | 26 % | 3 % |
| Wernigerode | 3 % | 1 % |
| Halle | 40 % | 9 % |
| Mean | 19 % | 5 % |

Town streets rose in the same eight routes from about 11 to 15 % on average: a loop from a town centre leaves through side streets instead of along the main road. All eight answered in 2.4 to 6.5 seconds and lie within about 8 % of the wished length.

The owner's loop: 13.1 → 12.3 km, woods 44 → 77 %, beside water 18 → 30 %, asphalt and concrete about 30 → 5 % (and 8 % paving), nothing walked twice.

The Brocken loop from Ilsenburg: 15,851 m, 531 m climb, Ahrensklint and Brocken, the same line metre by metre with old and new code and tiles.

## Checks

- `test_terrain.py`: 11 passed. Both regions were rebuilt and validated.
- `npm run build`: 639 files, no failure.
- `npm test`: 2,888 tests, 2,869 passed, 18 skipped, 1 failed. `Phase 1 V2 committed-range diff-check evidence` also fails on `main`.
- `routeAcceptance.test.js`: 10 passed. `configure-research-app.js --check`: verified.
- iOS: 76 unit tests of the affected classes and 9 UI tests (`ResearchRouteVariantsUITests`, four of `RouteCardPhotoUITests`) passed. "Unterwegs" was looked at with live photos for both of the owner's tours, in light, dark and the largest text size.
- The personal phone build succeeds. The owner has not judged this version yet.
- Not run: the other iOS tests, a Release build.

## Open

- Traffic, woods and water are only known in Niedersachsen and Sachsen-Anhalt (snapshot 28 December 2026, usable until 4 January 2027). Elsewhere planning avoids roads only by their kind.
- Loops in big cities stay urban.
- Many places near Lüneburg have no free photo. Their cards show a drawing.
- Water still has no name.
- Next: a daylight note without route weather, then a clear message when a stated length cannot reach the named place.
- The way to `main` is unchanged from the Phase 44 handoff.
