# Hiking phase 20 — avoiding repeated approaches, 2026-12-21

Backend draft on `codex/hiking-routing-phase20` following Phase 19 e592165 with main 4cabc8b. No iOS change, merge or deployment.

- Locate reverse traversals with the existing arc measurement and split runs around ordered stops. Count both directions. The internal intervals do not enter public route evidence.
- Multi-day hiking comparisons now reject more than one extra metre of reverse overlap even when the ratio falls. A reduction of at least 500 m and a smaller ratio can independently qualify if classified street runs, trail minimum, street and available pavement bounds, requested preferences and existing effort checks hold. Bounds compare like endpoints and cannot establish the true surface of unknown sections.
- With at least 1 km of overlap and an approach of at least 500 m, try one additional sourced junction for a different approach or departure on interactive multi-day Geoapify/ORS hikes with an archive. Only use spare budget, preserving two reserved route attempts. Keep stop order, provider validation, local checks and the previous winner. Explicit forest comparisons still use at most two paths, so skip the extra trial when another candidate already needs woodland evidence.
- Search centres and direct distance estimates rank junctions only. The method cannot establish that an alternative access path exists. Extra routing can consume one more request within the existing cap. No archive or no usable road metadata means no targeted trial.

## Public Harz test

Four authorized Geoapify requests, all HTTP 200, fixed public stops Ilsenburg – Brocken – Böser Kleef – Prinzensicht – Thale, local OSM archives. No Gemini, ORS, paid upgrade or field test. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

- Baseline 60.403 km and Phase 19 winner 61.523 km both measured 9,743 m reverse overlap, including 7,630 m at Brocken and 2,099 m at Prinzensicht.
- An exploratory midpoint probe near Prinzensicht gave 61.668 km with 9,161 m overlap but lost the Phase 19 street improvement. The final search prioritizes longer approaches toward adjacent stops. Its Brocken candidate gave 61.247 km and unchanged overlap.
- Final offline replay used three responses and retained the 61.523 km Phase 19 route with three visits. No real-world reduction on this example. Next check whether candidate approaches reconnect to the same stem before the highlight and compare multiple regions. Preserve required stops.

## Verification

Node 22.22.3 locked install, build (610 files), 98 targeted tests, 10 route acceptance tests, research configuration and staged diff check passed. Full backend suite had 2,720 passes, 18 skips and the known historical stagingPhase1V2DiffCheckEvidence failure. No fresh main suite or iOS build in this backend draft. Repeat branch and main checks before merge.
