# Hiking phase 15 — multi-day choices, 2026-12-20

Branch `codex/hiking-routing-phase15` continues Phase 14 f8378e6 with main 4cabc8b included. Backend only. No merge or deployment.

- Keep planner suggestions for discovery. Exclude only suggested desiredFeatures from multi-day wish protection. Preserve structured wishes, named stops, required IDs, explicit and saved preferences.
- Compare conservative distance-weighted street and trail bounds. Missing classifications widen the interval. For flexible hikes omit alternatives with at least two thirds classified streets unless they add a fulfilled wish. Allow up to 15% effort and score margin for a 12.5 percentage point improvement among comparable options. A requested forest comparison can use one spare bounded lookup. These thresholds are heuristics.
- Suppress alternatives with at least 80% overlap both ways within 40 m on multi-day trips. Keep the primary and existing routing caps.

## Public Harz trial

Replayed the two Phase 14 prompts and a third requiring both Brocken and a viewpoint. Local backend with fixture auth, live Gemini parsing, selection and review, schema 3 requests with Phase 14 Ilsenburg and Thale coordinates, local regional archives and live Geoapify. Three HTTP 200 responses. Nine Gemini, seven places and nine routing requests. No additional services enabled.

- Open trip retained 39.76 km primary and chose 35.27 km via Bielsteinklippe and Teufelsmauer (50.5% classified street minimum) over the direct 30.92 km (73.2% minimum).
- Brocken retained 59.98 km via Prinzensicht and offered 50.68 km via Brocken alone, saving 395 m ascent. The shorter path still has 15.1% reverse overlap and at least 46.5% streets.
- Explicit viewpoint returned only the 58.16 km route via Brocken and Hexentanzplatz. Both requirements were marked on route.

Street classes include service roads and pedestrian streets. No live forest verification, current conditions, overnight results, separate review of alternatives, Swift run or field comparison. First two primary reviews each retained one unconfirmed wish. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

## Checks and next step

Node 22.22.3 locked installs and builds passed on main and branch. Full suite main 2,588 passed, branch 2,703 passed, each with 18 skips and the same historical whitespace evidence failure in stagingPhase1V2DiffCheckEvidence.test.js. Route acceptance 10/10 and research configuration passed on both. All 40 route variant tests passed including six new cases. Next validate on other corridors and improve candidate generation when all routes still follow substantial streets or retrace segments.
