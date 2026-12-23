# Hiking routing Phase 33 — live recheck and first run in the app

Branch `codex/hiking-routing-phase33` continues Phase 32 at cfb44d4 and contains main 74a2208. Draft. No deployment, hosting, production setting or database change.

## Live recheck, 23 December 2026

14 of 16 authorized [Geoapify](https://www.geoapify.com/) hike calls used, all HTTP 200. Same setup as Phase 32 (5 km forest loop, public starts, local tiles), with the final Phase 32 selection code. Maps © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL. Retraced is the measured reverse overlap. Woodland counts 24 samples.

| Start | Phase 32 trial | Now |
| --- | --- | --- |
| Vienna 48.277021, 16.3336572 | 5,024 m, 35%, 23/24 | 5,096 m, 15%, 23/24 |
| Vienna 48.2765, 16.3339 | 5,121 m, 36%, 23/24 | 5,193 m, 17%, 23/24 |
| Lüneburg | not measured | 5,072 m, 0%, 21/24 |
| Como | 4,882 m, 32%, 14/24 | 4,851 m, 0%, **7/24**, 64–69% paved |
| Vianden | 5,343 m, 2%, 16/24 | 5,044 m, 7%, 14/24 |
| Thale | 5,205 m, 24%, 23/24 | 5,251 m, **31%**, 20/24 |
| Lecco | 5,695 m, 13%, 9/24 | 5,338 m, **26%**, 2/24 |

Como and Thale reuse a route measured in Phase 32, now chosen first. Vienna and Lüneburg are clearly better. Thale and Lecco are worse, and Como traded woodland for a real circuit.

Wider search limits for the strict cost case would restore the earlier Thale route. They also bring back a proposal that measured 32% in Como and one with 100% in Saxon Switzerland. Not adopted, because these few places would decide the setting.

## First run in the app

Simulator (iPhone 17 Pro, iOS 26.5), Debug build, the personal test lane of the backend on this Mac and a local `regions.json` with nine regions. 6 of 8 authorized Geoapify calls. **Gemini was not used:** no key was available locally, so a fixed answer replaced the prompt reading. Place names were resolved by Apple. Geoapify place search and Overpass were blocked, so mapped highlights and local notices are untested here.

| Prompt | Result in the app | Backend time |
| --- | --- | --- |
| 5 km Waldwanderung ab Kahlenbergerdorf, Wien | 5.3 km, 0% retraced, 19/24 | 2.2 s |
| 5 km Waldwanderung ab Vianden | 5.0 km, 7%, 14/24 | 1.3 s |
| 5 km Waldwanderung ab Thale (town centre) | 5.6 km, **36%**, 8/24 | 1.6 s |
| 5 km Waldwanderung ab Kurort Rathen, Sachsen | question which place is meant, only one option | – |

Found and fixed:

- The personal test lane did not pass the map settings to the planner. Hosted maps would have had no effect on the owner's iPhone. `DYNAMIC_HIKING_JUNCTIONS_ARCHIVE`, `DYNAMIC_HIKING_TERRAIN_ARCHIVE` and `DYNAMIC_HIKING_PLACES_ARCHIVE` are now passed on when set.
- The forest wish was shown as "Forest" in the German app and always as "requested only". The guide now carries the sampled share as `forestPercent` (optional, older apps ignore it). The badge reads "Wald, ca. 58 % laut Karte" and counts as met from 50%.

Open:

- Thale: a 5.1 km circuit without retracing was measured but had 4 instead of 8 woodland samples, so the 36% route stayed. The rule needs a decision for places with little woodland around the start.
- Kurort Rathen: the app asks although it offers a single match.
- A start on a winding way still cannot be placed exactly, because the tiles hold no shape between junctions. In Thale that makes the prediction about 340 m too short.
- Each real plan also uses about four Geoapify place queries besides two or three routes. That counts against the daily free quota.

## Checks

- Node 22.22.3 build: 622 files, no failure. `npm test`: 2,779 tests, 2,760 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main).
- Route acceptance 10/10, research configuration check and `git diff --check` clean.
- iOS unit tests: 1,303 tests, 3 skipped, 3 failed. The three StoreKit tests fail the same way without this change (simulator StoreKit session). Guide story and wish coverage UI tests pass (4). Debug and Release simulator builds succeed.
- Not run: full UI suite, physical iPhone, GitHub map workflow, real upload.

## Next step

Decide on hosting, then test on the iPhone with real Gemini. Merging the stack to main is a separate decision, because main deploys the backend. No raw tracks, map extracts, elevation tiles or keys are in Git.
