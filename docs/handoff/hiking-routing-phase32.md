# Hiking routing Phase 32 — elevation, router cost model, mapped path difficulty

Branch `codex/hiking-routing-phase32` continues Phase 31 at 05847b3 and contains main 74a2208. Backend and archive builder. Draft. No deployment, hosting, production setting or database change.

## Findings

- **Cost model.** Measured Geoapify hike routes agree with the published default walking costs of the open-source router Valhalla, including slope. On 72 cached legs the share of the predicted path rose from 74% to 93%, and exact legs from 36 to 61. Every tested change to the default values was worse. Geoapify does not document this, so it can change.
- **Path difficulty.** Geoapify uses graded mountain paths without reporting them. The Phase 31 winner in Saxon Switzerland contained 143 m mapped as `alpine_hiking` (T4) and 117 m as T3. Luxembourg had 57 m of T3. The Phase 31 report did not mention this.

## Decisions

- `walks.json` is now schema 5: binary columns, router cost in both directions and SAC rating per connection. Older archives are refused and must be rebuilt. Elevation comes from the public Terrain Tiles on AWS, worldwide. Attribution is in `NOTICE.txt`.
- A proposal must work when slope, stairs and rating count normally, 40% less and 40% more.
- Mapped SAC ratings are added to measured Geoapify hiking routes (`pathDifficulty.js`), so the existing guide hint can use them. Without tiles the rating stays unknown.
- An **automatic** loop is rejected above T1 for an easy or gentle request, T2 by default and T3 for a hard request (`difficulty_evidence_conflict`). Places the user chose are not affected. Unrated paths are not proven easy.
- Estimates that the network refutes, and forks first mapped in the last 60 days, no longer use a routing call.

## Live trial, 22 December 2026

All 30 authorized [Geoapify](https://www.geoapify.com/) hike calls used: 29 recorded HTTP 200, one optional comparison in Rotorua without a recorded answer. 5 km forest loop, public starts, local tiles, no Gemini, no geocoding. Maps © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL. Retraced is the measured reverse overlap. Woodland counts 24 samples.

| Start | Phase 31 | Phase 32, live |
| --- | --- | --- |
| Vienna 48.277021, 16.3336572 | 5,626 m, 6%, 22/24 | 5,024 m, **35%**, 23/24 |
| Vienna 48.2765, 16.3339 | 5,380 m, 41%, 23/24 | 5,121 m, 36%, 23/24 |
| Luxembourg | 4,780 m, 15%, 19/24, up to T3 | 4,846 m, 3%, 10/24, 60% paved |
| Harz | 4,950 m, 17%, 16/24 | 5,058 m, 0%, 16/24 |
| Saxon Switzerland | 6,445 m, 12%, 22/24, up to T4 | 5,284 m, 0%, 19/24, no rated path |
| Portland | 4,970 m, 3%, 18/24 | 4,996 m, 3%, 18/24 |
| Como | 6,059 m, 0%, 11/24 | 4,882 m, 32%, 14/24, T2 |
| Takao | 4,117 m, 26%, 15/24 | 4,579 m, 33%, 16/24 |
| Rotorua | 5,018 m, 0%, 24/24 | 4,924 m, 0.5%, 24/24 |
| Lüneburg | 4,402 m, 0%, 20/24 | not measured, no call left |
| Thale (new) | – | 5,205 m, 24%, 23/24, T2 |
| Vianden (new) | – | 5,343 m, 2%, 16/24 |
| Lecco (new) | – | 5,695 m, 13%, 9/24, 62–76% paved |
| Okutama (new) | – | no loop |
| Queenstown (new) | – | no loop |

Length is closer to 5 km at seven of the nine repeated starts (mean deviation 3% instead of 10%). Retracing fell at four, stayed about equal at two and rose at three (Vienna 1, Como, Takao). The measured version is therefore safer and closer in length, but not a clear overall gain in retracing.

## Changes after the trial, checked offline only

- **Vienna.** The better alternative (18% and 20% retraced, same woodland) had already been measured but lost, because a route without any road record was treated as worse than one with partial records. Both now compare with the same worst case. On the two measured pairs the final code picks the better loop.
- **Near ties.** A small cost difference decided whether the router walks back. The best 24 proposals are now checked for this.
- **Start.** The start joins the nearest nearly straight way instead of the nearest junction. In Como that junction was 50 m away, the way about 2 m.
- **Costs count for more.** The 40% higher case removes two proposals that measured 32% and 100% retraced. It also removes a few that measured well.

Prediction of the final code against 37 cached routes from both phases: length error 0.9%, retrace error 5.6 points, 29 of 37 within 5 points. These routes were used to choose the settings, so this is not an independent check. Five unseen places predicted beforehand had 3.2 points and 3.5% (6 routes). Vienna remains the weak spot: most misses are there.

The first proposals for Vienna, Lüneburg, Vianden and Lecco changed and have **not** been measured. Lüneburg is predicted at 4,988 m without retracing. In Thale the new first proposal measured 31%, worse than the live winner. In Okutama the model finds no acceptable loop and now uses no call. That matches the three failed live attempts.

## Limits

- Router maps are older than OpenStreetMap. In Queenstown two routes also crossed a trunk road and were rejected.
- A rating is only as good as its OSM tag. Missing tags stay unknown, and T2 is still allowed by default.
- Nine regions take 471 MB including trail forks. Their 127 elevation tiles need 3.1 GB while building.
- Not tested with real hosting or in the iOS app.

## Checks

- Node 22.22.3 build: 622 files, no failure.
- `npm test`: 2,777 tests, 2,758 passed, 18 skipped, 1 failed. The failure is the known Phase 1 V2 committed-range whitespace check, which also fails on main.
- Route acceptance 10/10, research configuration check and `git diff --check` clean. Four Python test files pass.
- Not run: iOS build, workflow on GitHub, real upload.

## Next step

Decide on hosting so the maps can be tested in the app. Before that, a small live recheck of Vienna, Como, Lüneburg and Thale, with new approval. No raw tracks, map extracts, elevation tiles or keys are in Git.
