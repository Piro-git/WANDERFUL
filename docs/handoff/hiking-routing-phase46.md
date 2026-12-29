# Hiking routing Phase 46 — Highlights along the way, the ground underfoot, and a last try that works

Branch `codex/hiking-routing-phase46`, stacked on Phase 45 (PR #147). Backend and app. Not merged, nothing deployed.

## What was missing (owner, first phone test, 29 December 2026)

- "Von hier starten" gave a good 13.1 km loop, but no highlights below it. The loop runs 44 % through woods and 18 % beside water, but no named place lies within 50 m, and only those were shown.
- The owner would like to see the ground as in Komoot, in the Wanderful look. The app already had the data and only said "paved" or "unpaved" deep in the details.
- "15 km loop from Ilsenburg with viewpoints" ended without a route. The model chose places too far away five times, then the planner gave up.

## Changed

**Highlights** (`forestAreas.js`, `woodlandTiles.js`, `nearbyHighlights.js`, `RouteHighlightsView.swift`)
- New client feature `trail_highlights`, sent for every hike. Up to three long parts in the woods and three beside water come back as `stretches` (at least 400 m, gaps up to 150 m are bridged).
- With the feature named places count up to 300 m beside the way, now also areas, huts, springs, ponds, described sights and at most two places to eat. The app shows how far each lies off the way.
- `historic=memorial` is left out: stumbling stones for victims appeared as sights.
- "Highlights am Weg" is a visible list in walking order. Each row opens the map on that part or place.
- The guide names the longest part in the woods instead of two street names when a loop has no stops.

**Ground** (`RouteGround.swift`, `RouteGroundView.swift`)
- "Wege und Untergrund" shows two strips in walking order with kilometres and shares: ground (natural, gravel, asphalt, paving …) and kind of way (path, track, street …).
- Unmapped parts are shown as "Nicht eingetragen". With less than half of the route mapped nothing is shown.
- Saved routes keep the new data. Routes saved earlier show the shares without the order.

**Last try** (`applicationSelection.js`, `planner.js`, `composition.js`)
- When the planning model fails or its choices all fail, the application now measures its own loop past a wished place near the start (about 15 % of the length away). The way back over the mapped paths fills up the length. The answer says that Wanderful chose the stops itself.
- When the reviewer asks for a better match and no route is left, such a loop also replaces the reviewed route if it answers more of the wishes. Found on the Mac: 10 km from Lüneburg with a view came back without any viewpoint.
- Woods, water and places along the way now come with every kind of answer. The route before an unfinished revision and the application's own route lacked them.
- On by default for hikes on openrouteservice only, with two extra routes for each of at most two proposals. `DYNAMIC_RESEARCH_APPLICATION_FALLBACK=disabled` turns it off. All other providers and activities are unchanged.

**The backend must be live before this app.** An older backend rejects `trail_highlights`, and the app sends it for every hike.

## Measured (29 and 30 December 2026)

Nine requests with a wish for a view or a waterfall, real model and services, seven towns: all nine gave a route, 0 to 20 % walked twice. The failure on the phone was therefore not the rule. In Goslar no waterfall was reached; the answer names a pond.

Without any model, only the new last try, openrouteservice:

| Start | Asked | Got | Walked twice | Stop |
| --- | --- | --- | --- | --- |
| Ilsenburg | 15 km | 15.0 km | 1 % | Halberstädter Berg |
| Thale | 12 km | 12.9 km | 5 % | Bodetor |
| Lüneburg | 10 km | 10.1 km | 4 % | Loreley |
| Bad Harzburg | 12 km | 11.7 km | 6 % | Rudolfklippe |
| Wernigerode | 10 km | 10.0 km | 3 % | Agnesberg |
| Göttingen | 12 km | 11.8 km | 7 % | Helenen-Blick |
| Goslar | 10 km | 10.0 km | 5 % | Herzberger Teich |

Four deliberately bad choices from Ilsenburg (Hermannsklippe, Rabenklippen, Renneklippen, Zeterklippen) ended without a route in three cases before the near stop was preferred. Now all four give the 15.0 km loop.

## Checks

- `npm run build`: 639 files, no failure.
- `npm test`: 2,886 tests, 2,867 passed, 18 skipped, 1 failed. `Phase 1 V2 committed-range diff-check evidence` also fails on `main`.
- `routeAcceptance.test.js`: 10 passed. `configure-research-app.js --check`: verified.
- iOS: 241 unit tests of the affected classes and the 5 UI tests of `ResearchRouteVariantsUITests` passed. Both sections were looked at in light, dark, English and the largest text size, drawn from the owner's tour.
- The personal phone build succeeds and is installed on the owner's phone. The owner has not judged it yet.
- Not run: the other iOS tests, a Release build.

## Open

- Woods and water parts need the walking tiles: Niedersachsen and Sachsen-Anhalt only (snapshot 28 December 2026, usable until 4 January 2027), and routes up to about 50 km. Elsewhere the list holds places only.
- Water has no name yet: "Am Wasser entlang", not "An der Ilmenau".
- Other route options carry places, but no woods and water parts.
- openrouteservice allows 40 requests a minute on the free quota. Several failing requests at once can reach it.
- Next: a daylight note without route weather, then a clear message when a stated length cannot reach the named place.
- The way to `main` is unchanged from the Phase 44 handoff.
