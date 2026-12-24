# Hiking routing Phase 36 — famous highlights for tours of several days

Branch `codex/hiking-routing-phase36` continues Phase 35 at c572195. Draft. No deployment, hosting, production setting or database change.

## Goal

The owner's original example: "Three days in the Harz with friends." ChatGPT named start, highlights and destination, Komoot joined them along forest paths over the Brocken. Phase 35 handled the paths. This phase handles the highlights. Three things stopped them:

| Before | Now |
| --- | --- |
| Search at most 5 km beside the straight line. The Brocken lies about 8 km off Ilsenburg–Thale. | The days decide how far a tour reaches: 20 km a day (easy 14, hard 24), divided by 1.45 because paths wind. |
| Places ranked by the smallest detour | Places ranked by how well known they are |
| Three stops for the whole tour | Two stops a day, at most six, when the app announces that it accepts them |

## How it works

- **Bundled index** (`knownHighlightsData.js`, 28,915 places, 1.6 MB). Peaks, waterfalls, caves, rocks, viewpoints, castles and observation towers from OpenStreetMap, with the number of Wikipedia languages that describe them. At least three languages; editions written largely by bots do not count. Built by `backend/scripts/build-known-highlights.js` from public sources without a key. Rebuild it by hand every few months.
- **The index only proposes.** For each tour one Overpass query reads up to 24 proposals again. A place is offered only if it still has the same Wikidata identity and a walkable way within 95 m that does not exceed the grade limit. Ski lines, tunnels, ice and via ferratas do not count. A summit from 2,500 m, or without a mapped height, also needs a graded path. If fewer than eight remain, 24 more are read once.
- **If Overpass fails,** Geoapify looks up the four best-known names. The mapped element must be the same.
- **Selection** (`highlightSequences.js`). For each number of stops it compares the possible sets in their shortest order: fame minus detour, long gaps and out-and-back spurs. Named and required places come first. The result is a suggestion for the model and the choice when the model fails.
- **Six stops** need the new client feature `six_trip_stops`. The app sends it only for hikes over several days. Older apps still get three. The guide, saved routes and the condition recheck accept six.

Day hikes and loops do not use the index. Places without any known sight keep the earlier behaviour.

## Results

Selection by the real code with real map data, **without a language model**. Only the Harz tour has a measured route, see below. Reach and distance are straight lines.

| Tour | First suggestion |
| --- | --- |
| Harz, Ilsenburg–Thale, 3 days | Schloss Ilsenburg, **Brocken**, Königshütter Wasserfall, Baumannshöhle, Rosstrappe |
| Saxon Switzerland, Rathen–Hinterhermsdorf, 3 days | Bastei, Lilienstein, Zirkelstein, Belvedér, Pravčická brána, Kuhstall |
| Snowdonia, Llanberis–Betws-y-Coed, 3 days | Dolbadarn, Yr Wyddfa, Glyder Fawr, Dolwyddelan, Swallow Falls, Gwydir Castle |
| Lake District, Keswick–Ambleside, 3 days | Castlerigg, Walla Crag, Lodore Falls, Scafell Pike |
| Nikko–Yumoto, 2 days | Kegon Falls, Mount Nantai, Ryuzu Falls |
| Madeira, Arieiro–Santana, 2 days | Arieiro, Ruivo, Achada do Teixeira |
| Moselle, Cochem–Kobern, 3 days | Reichsburg, Coraidelstein, Burg Eltz, Ehrenburg, Burg Thurant, Schloss von der Leyen |
| Yosemite, Valley–Tuolumne, 3 days | Staircase Falls, El Capitan, Sentinel Dome, Illilouette Fall, Nevada Fall |

**Harz length, predicted** on the local walking network: 60.0 km for three days, 1.48 times the straight lines. The plan assumed 60 km and 1.45. Longest leg: Baumannshöhle–Rosstrappe, 16.7 km. This is a prediction. The measurement follows.

### Measured Harz tour (24 December 2026)

The owner approved up to 24 free Geoapify requests for this tour. Eight were used: four for places, four for routes. The real planner ran with cached Overpass answers. **The choice of the language model was simulated:** it took the first suggestion.

| | Highlights only | With trails between them (chosen by the planner) |
| --- | --- | --- |
| Length | 60.4 km | **59.9 km** |
| Ascent, walking time by Geoapify | 1,570 m, 17.0 h | 1,633 m, 17.0 h |
| Paved, unknown surface counted as unpaved / as paved | 52 / 57% | **30 / 38%** |
| Primary and secondary roads | 13.8 km | **4.1 km** |
| Walked twice | 8.6 km | **2.1 km** |
| On signposted hiking routes (OpenStreetMap, within 15 m) | 55% | **64%** |

The prediction of 60.0 km was right. The Brocken is reached at km 12.9 by Ilsetal and Hirtenstieg.

- **Still weak:** 1.8 km beside or on the B 27 before Rübeland, 1.2 km on the L 94, and the 5.5 km from Rosstrappe down to Thale, mostly paved.
- **More forks do not help.** Up to 16 instead of 8 forks, tried in a throwaway copy, used 13: 61.2 km and the same paved share. The limit stays at eight.
- **Gap found:** when the language model fails, the planner's own fallback skips the trail step and returns the first column. Not changed yet.
- The result does not name places to stay overnight.

One Overpass query took 0.1 to 0.3 s in 16 tries. The Harz query first exceeded the 8 s limit twice and later took 0.3 s twice, so that was server load. In such a case the Geoapify fallback applies. It has only been tested with fixtures.

## Limits

- **Two days in the Harz do not reach the Brocken** from Ilsenburg to Thale. That needs about 38 km in straight lines, the reach is 30 km.
- High mountains stay thin: around Zermatt only the Gornergrat remains, because the famous summits are climbs. Around Tongariro nothing is confirmed, because no mapped path ends at the summits.
- Not in the index: lakes, valleys, passes, capes, city sights and named trails.
- Fame is no proof of beauty, access or opening hours, and nothing says so in the app.
- The selection does not see rivers. Zirkelstein–Belvedér crosses the Elbe, and the local network has no bridge or ferry there.
- In the Dolomites the first suggestion includes high Tofana summits. They have a graded path nearby, but the route itself still has to pass the grade check.

## Checks

- Node 22.22.3 build: 628 files, no failure. `npm test`: 2,808 tests, 2,789 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main).
- 19 new backend tests: index and builder rules, live confirmation, fallback, reach, selection, the three-stop limit for older apps, planner, router and recheck. Two older tests had the previous point limits as bounds and were adapted.
- Route acceptance 10/10, research configuration check and `git diff --check` clean.
- iOS unit tests: 1,309 tests, 3 skipped, 3 failed. These are the same StoreKit tests as in Phases 33 and 34. Three new tests cover six stops with guide, map numbers, recheck and saving, and the limits. Debug and Release simulator builds succeed.
- "Three days in the Harz" ran through the real planner with cached map answers and a **stand-in for the router**: five stops and a complete guide.
- **Not run:** Gemini, UI tests, a look at six stops on the screen, a physical iPhone.

## Order and open decisions

- **Deploy the backend before an app that sends `six_trip_stops`.** An older backend rejects unknown client features. The same holds for `hiking_providers`.
- The stack conflicts with main (95be9a6) in `TrailMind/Views/Onboarding/OnboardingComponents.swift`. Merge main before any merge to main.
- The index is a database derived from OpenStreetMap (ODbL 1.0) and the first map data in this repository. Its header names the licence, and the script reproduces it.

## Next step

1. Let the fallback without a language model use the trail step too.
2. Suggest where each day ends.
3. Run the tour once with Gemini. This needs a key and new approval by the owner.
4. Compare the result with the owner's real ChatGPT and Komoot tour (link or GPX still missing).
5. Decide on hosting for the iPhone test and on merging the stack.
