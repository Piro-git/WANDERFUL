# Hiking routing Phase 31 — woodland tiles, walking network, many regions

Branch `codex/hiking-routing-phase31` continues Phase 30 at 9f754ae with main 74a2208 merged. Backend, archive builder and one disabled workflow. Draft. No deployment, hosting, production setting or database change.

## Decisions

- **Woodland tiles** (`woods.json`). One bit per 0.0001 degree, the precision route samples are rounded to. Polygons are assembled for the whole region before tiling, so large woods survive. Clearings that are members of a woodland relation are decided by their own tags. Missing tiles, points outside the outline and areas that could not be assembled are unknown, never "no woodland". The older regional file and the online lookup still follow.
- **Walking network** (`walks.json`). Lengths, way kinds and woodland share between shared OSM nodes. The backend uses it to choose which turns deserve a routing call. A proposal must work under three assumed router preferences. Measured geometry, distance and access still come only from the router. Without the tiles the Phase 30 estimate remains.
- **Regions** (`regions.json`). Each Geofabrik region is built, checked and published on its own. The backend reads at most four regions near the start. One failed or stale region does not affect the others.
- **Final choice.** For a forest-only wish a real circuit (at most 10% retraced) can replace a loop that retraces at least 25%, if it saves at least 750 m and 20%, stays at least half in mapped woodland and loses at most 3 of 24 samples. Street and surface limits remain. This deliberately changes one Phase 28 test.
- `hiking-map-refresh.yml` is off until the repository variable `HIKING_MAPS_ENABLED` is `true`. It needs approved R2 storage and Actions minutes first.

## Live trial, 22 December 2026

24 of 30 authorized [Geoapify](https://www.geoapify.com/) hike calls used, all HTTP 200. 5 km forest loop at ten public starts, local tiles, no Gemini, no geocoding. Maps © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL, December 19 to 21. Retraced is the measured reverse overlap. Woodland counts 24 samples.

| Start | Earlier result | Phase 31 |
| --- | --- | --- |
| Vienna 48.277021, 16.3336572 | 6,446 m, 24% retraced, 20/24 | 5,626 m, 6%, 22/24 |
| Vienna 48.2765, 16.3339 | none | 5,380 m, **41%**, 23/24 |
| Luxembourg | 5,674 m, 0%, 12/24 | 4,780 m, 15%, 19/24 |
| Harz | 4,025 m, 38%, 9/24 | 4,950 m, 17%, 16/24 |
| Lüneburg | 4,402 m, 0%, 20/24 | same loop |
| Saxon Switzerland | 6,080 m, 9%, 22/24 | 6,445 m, 12%, 22/24 |
| Portland | 5,576 m, 22%, 16/24 | 4,970 m, 3%, 18/24 |
| Como | none | 6,059 m, 0%, 11/24, 58–61% paved |
| Takao | none | 4,117 m, 26%, 15/24 |
| Rotorua | 6,229 m, 27%, 0/24 | 5,018 m, 0%, 24/24 |

All ten starts now return a loop. Eight retrace at most 17%. Lengths range from 4,117 to 6,445 m for the 5 km wish. A free offline replay of the final code returned the same ten winners. Saxon Switzerland is slightly worse than in Phase 28. The first Vienna start tuned the router assumptions, so it is not an independent result. Earlier results come from Phases 27 to 30, partly with other starts (the Phase 29 Como control was shifted by 453 m) and older woodland extracts. This is a small sample, not a reliability rate.

## Limits

- In that replay 6 of 22 proposals failed, five for retracing and one for length. The two Vienna starts are about 60 m apart and share the same first proposal, yet end very differently. The router leaves predicted trails there for longer or paved ways. In Harz it avoided narrow or rough paths. Hills are not in the tiles.
- Learning from the ways used by earlier calls was tested offline on 14 cached later proposals. Retrace error went from 6.4 to 5.7 points at best and rose in the other two settings. Not adopted.
- Woodland is mapped area at sample points, not canopy, surface or access verification.
- The regional catalog was tested with local files and mocked HTTPS, not with real R2 storage. A region is limited to 48,000 tiles, so very large countries must be split.
- Builds on one Mac took about 25 s (Vienna) to 4 min (Niedersachsen) per region. The current archives of the nine regions add up to 360 MB. Planet-wide time and storage are not measured.

## Checks

- Node 22.22.3 build: 621 files, no failure.
- `npm test`: 2,768 tests, 2,749 passed, 18 skipped, 1 failed. The failure is the known Phase 1 V2 committed-range whitespace check, which also fails on main.
- Route acceptance 10/10, research configuration check and `git diff --check` clean. Four Python test files pass.
- Not run: iOS build, workflow on GitHub, real upload.

## Next step

Add elevation to the walking network and compare predicted with measured legs again, starting with the second Vienna start. Decide separately about hosting before any region is published. No raw tracks, map extracts or keys are in Git.
