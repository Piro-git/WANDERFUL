# Hiking routing Phase 44 — Wanderful chooses the start

Branch `codex/hiking-routing-phase44`, stacked on Phase 43 (PR #145). Backend and app. Not merged, nothing deployed.

## What went wrong (phone, 26 December 2026)

- "Eine Runde über den Brocken" asked for a start. "Harz" was not accepted, so the owner had to pick a town. From Ilsenburg the loop became 28 km and 10 hours, although no length was asked for.
- "Eine Runde durch den Wald bei Lüneburg" began at the town centre. About 21 % of it was in the woods.

## Changed

**Reading the request** (`parseIntent.js`)
- One famous summit or sight without a start gets a suggested start, chosen for a day of about 10 to 18 km. A sight whose name exists in several places gets none, and the app asks as before.
- "In/um/rund um <town>" counts as an area when the wish is a walk in the woods. "Ab <town>" stays the user's start.
- Two swapped letters count as one typing slip ("Illsneburg"). "Um den Eibsee" is read as "Eibsee".

**Start chooser** (`openStart.js`), new client feature `open_start`, hiking loops only
- Woods: compares named stops, stations, car parks and trailheads within 6 km by the mapped paths and woodland around them, then the best loops from up to four of them. The start moves only when that is clearly better than the town centre.
- One named sight without a stated length: looks for the village or station from which the sight is a normal day out, at most 18 km there and back.
- Never moves a start the user wrote, picked or stands at, and never for a wheelchair or stroller. Limit 6 seconds. Without an answer the start stays.
- When the user's own start makes the day long, the answer carries `closerStart` as a hint only.

**App**
- An area typed as the answer to the start question is added to the request, which is read once more. The app does not ask a second time.
- The result says where the loop begins and why. For a long day from the user's own start it offers "Ab Schierke planen".
- The answer is accepted only when the measured path begins at the reported start, within 8 km of a town or 65 km for a named sight.

Older apps do not send the feature and get the previous behaviour. **The backend must be deployed before an app that sends it.**

## Measured (26 December 2026)

| Request | Before | Now |
| --- | --- | --- |
| Loop over the Brocken, no start (Gemini, openrouteservice, 17 s) | Ilsenburg: 27.9 km, 1,068 m, 10 h | Schierke: 16.7 km, 530 m, 5.6 h, over Ahrensklint |
| Loop in the woods near Lüneburg (Gemini, openrouteservice, 25 s) | town centre, about 21 % woods | stop Deutsch Evern Petersberg: 10.1 km, 72 m, 2.7 h, 81 % woods |
| Loop over the Brocken from Ilsenburg (scripted model) | 26.1 km, 9 h | unchanged, with the hint to Schierke |

About 18 requests were read by the real model. All gave the wanted start or question. "Um den Eibsee" was fixed afterwards.

## Checks

- `npm run build`: 638 files, no failure.
- `npm test`: 2,868 tests, 2,849 passed, 18 skipped, 1 failed. `Phase 1 V2 committed-range diff-check evidence` also fails on `main`.
- `routeAcceptance.test.js`: 10 passed. `configure-research-app.js --check`: verified.
- iOS unit tests of the six affected classes: 149 passed. Not run: the other iOS tests, UI tests and a Release build. The new notes on the result screen have not been seen on a device.

## Open

- The start chooser needs the local map tiles, which cover a few test regions only. Elsewhere the town centre stays the start, and the suggested start for a sight comes from the model alone. Those tiles are too old after 27 December, about 22:00, until they are rebuilt.
- The second option of a walk in the woods can still lead through town.
- The note that a tour ends after sunset (`RouteDaylightNote`) belongs to route weather, which is switched off. Until then nothing warns about a 9 hour tour in December.
- From Phase 43: tell the user when a stated length cannot reach the named place.

## Continue here (29 December 2026)

1. Rebuild the local map data. The snapshot of 20 December passed the seven day limit on 27 December, so forest and path data are not used until then. `scripts/osm-junctions/refresh.py <region> --output <private folder>` for the forks, terrain and woods, `build_places.py` for the names. Niedersachsen and Sachsen-Anhalt cover the Harz and Lüneburg.
2. Owner's test on the phone: "Eine Runde über den Brocken", the answer "Harz", "Eine Runde durch den Wald bei Lüneburg", "ab Lüneburg" and three days in the Harz. No phone test of Phase 44 has happened.
3. Then the daylight note without route weather, and a clear message when a stated length cannot reach the named place.
4. Bringing the hiking stack to `main`: `codex/app-store-v1-routing` already joins current `main` with the hiking work through Phase 40 and resolves the onboarding conflict. Phases 41 to 44 are missing there. On 29 December they joined it without a text conflict in a trial merge. Nothing goes to `main` or live without the owner's approval, and the backend goes first.
