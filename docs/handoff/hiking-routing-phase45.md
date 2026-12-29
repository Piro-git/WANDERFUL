# Hiking routing Phase 45 — Woods, paths and water before streets

Branch `codex/hiking-routing-phase45`, stacked on Phase 44 (PR #146). Map tiles, backend and app. Not merged, nothing deployed.

## What went wrong (owner, 29 December 2026)

A 10 km loop with "Von hier starten" from the edge of the woods in Lüneburg led about 70 % through the town, as if a lake had to be fitted in. The woods and the Ilmenau begin right beside the start. The sheet offered no place to type a wish.

What the replay showed:

- The tour probably came from the other installed app (state of `main`, without the hiking phases). This is not proven.
- Phase 44 did better but not well: 39 % woods and about half of the way on town footways and paving stones.
- "Seen" from the profile never reached the backend. "Aussicht" from the profile did force a stop, which is the same kind of mistake.

## Changed

**Map tiles** (`scripts/osm-junctions`)
- Rivers, streams, canals, lakes and the coast are now in the walking tiles: a share per connection (walks schema 6) and a bitmap `water.json` (schema 7). "Beside water" means at most 60 m, 35 m for a stream.
- The backend still reads schema 5. Then the water share is unknown and not shown.

**Loops without a named stop** (`walkingLoops.js`, `circuitRouting.js`, `planner.js`)
- Woods, water and trails decide first. Streets and paved town ways count against a loop. A detour of up to 60 % is taken for a greener way out of town.
- A wish from the saved profile only tilts the choice. It no longer forces a stop. Named sights beside the way are a small bonus (`loopSights.js`).
- A stated wish for water in general is answered by the way itself: at least 15 % beside water, otherwise the previous search for a lake or waterfall runs. A lake the user names stays binding.
- Plain phrases such as "am Wasser entlang" or "durch den Wald" count as the measured wish. "An der Ilmenau" stays open, because the map share does not tell which water it is.
- The guide tells the measured shares of woods and water. Water nobody asked for is told from 10 % on.

**App**
- "Von hier starten" has an optional field "Worauf hast du Lust?" with Wald, Wasser, Aussicht and Ruhe, and room for own words. One tap still suffices.
- The request is now written in the interface language. Before, a German user got an English guide text for this one-tap request.
- "Seen" from the profile is sent as a liking for water, for hiking loops only.
- A wish the planner read from the words is no longer replaced by the profile when the app's word list missed it.
- The badges "Wald" and "Wasser" show the measured share, also when places were wished as well.

**The backend must be live before this app.** An older backend would look for a lake when the profile says "Seen".

## Measured (29 December 2026, openrouteservice, scripted model, 10 km from here)

| Start and wish | Phase 44 | Phase 45 |
| --- | --- | --- |
| Lüneburg, edge of the woods, no wish | 11.4 km, 39 % woods, 27 % footway, 22 % paving stones | 9.5 km, 88 % woods, 16 % water, 5 % footway, 2 % paving stones |
| same, profile "Aussicht" | forced stop, 54 % woods | same loop as above, passes the viewpoint |
| same, profile "Seen" | not sent by the app | 9.9 km, 88 % woods, 17 % water |
| same, Wald and Wasser chosen | – | 8.3 km, 93 % woods, 39 % water |
| same, Aussicht chosen | – | 9.7 km, 54 % woods, stop at the viewpoint |
| Lüneburg town centre, no wish | 8.3 km, 14 % woods, 53 % footway | 10.5 km, 56 % woods, 38 % water, 9 % footway |

20 towns on the tiles alone, 10 km without a wish: woods 31 → 49 %, trails 43 → 63 %, paved footways 28 → 11 %, streets 22 → 12 %. With a wish for water 40 % of the way lies beside it.

The real intent model read five requests in the new German form. All five gave the right start, length and wishes. Two full plans with the real model gave the same loops as the scripted one, in 9 and 7 seconds.

## Checks

- `npm run build`: 639 files, no failure.
- `npm test`: 2,878 tests, 2,859 passed, 18 skipped, 1 failed. `Phase 1 V2 committed-range diff-check evidence` also fails on `main`.
- `routeAcceptance.test.js`: 10 passed. `configure-research-app.js --check`: verified. Map tile tests: passed.
- iOS unit tests of the nine affected classes: 177 passed. UI tests of the sheet: 3 passed. The sheet was looked at in light, dark and the largest text size on the simulator. The personal phone build succeeds. Not run: the other iOS tests, a Release build, any test on the phone.

## Open

- Local tiles with water exist for Niedersachsen and Sachsen-Anhalt only (snapshot 28 December 2026, usable until 4 January 2027). Other regions work as before, without the water share.
- A chosen "Aussicht" still plans a stop first and the woods second.
- In a city the loop stays urban: Hannover 53 % woods, Osnabrück 25 %. In the heath near Schneverdingen no loop along water was found.
- In dark mode the bike and trail run icons on the cream tiles are hardly visible. This was so before.
- Next: a daylight note without route weather, then a clear message when a stated length cannot reach the named place.
- The way to `main` is unchanged from the Phase 44 handoff.
