# Hiking routing Phase 35 — trails between the highlights

Branch `codex/hiking-routing-phase35` continues Phase 34 at 986c5ce and contains main 74a2208. Draft. No deployment, hosting, production setting or database change. No iOS change.

## Are we still on track?

The yardstick is the owner's original example: ChatGPT names start, highlights and destination of a three-day Harz hike, Komoot joins them along forest paths. The review of the phases showed drift. Phases 24 to 34 dealt almost only with 5 km loops without highlights. The three-day Harz case was last checked in Phase 23. Nothing of Phases 1 to 34 is merged or live. Two gaps remained:

1. **Komoot's part.** Between the highlights the router follows roads even where a trail of similar length exists. This phase.
2. **ChatGPT's part.** Famous highlights are often never offered. Next phase, see below.

## What changed

- `trailways.js` finds the way a hiker would prefer between start, highlights and destination in the mapped walking network, and at most eight checked trail forks that make the router follow it. The forks are hidden shaping points, never shown as stops.
- `planner.js` has the router measure this once per plan, for point-to-point hikes on Geoapify or openrouteservice. The first route stays unless the measured one is clearly better.
- The same step now also rescues a route that was refused only for walking the same way twice.
- `betterTrailway` allows at most 15% more distance, 20% more time and 20% + 50 m more ascent (5% when the hiker wants it gentle). Documented streets must shrink by 5% of the hike (300 to 1,000 m). Pavement, the longest street run and retracing must not grow by more than 100 m. The path grade may not exceed the request's limit or the first route's grade. If forest was requested, woodland is measured for both routes.
- The hidden point limit of the hiking services rises from two to eight.

## Measured with Geoapify

Approved by the owner for this phase, up to 24 requests, no cost. 20 used, at least 70 free credits by the published rule (one per waypoint pair; route details and elevation may add to it). Public test points only. The highlights were given; Gemini was not called. The real planner made each decision. Street is the documented minimum share, woodland is sampled at 24 points.

| Hike | km | Street | Longest street run | Woodland | Walked twice | Result |
| --- | --- | --- | --- | --- | --- | --- |
| Harz day 1: Ilsenburg–Ilsefälle–Brocken–Schierke | 22.6 → 20.4 | 53 → 20% | 4.7 → 1.5 km | 38 → 54% | 8.3 → 0.7 km | before: refused, now: accepted |
| Harz day 2: Schierke–Altenbrak | 24.4 → 25.2 | 45 → 12% | 3.2 → 1.3 km | 38 → 58% | 0 | new route |
| Harz day 3: Altenbrak–Treseburg–Bodekessel–Thale | 16.0 → 15.9 | 46 → 34% | 2.5 → 1.6 km | 58 → 67% | 1.5 → 1.5 km | new route |
| Harz in one request: Ilsenburg–Brocken–Thale | 50.7 → 51.8 | 46 → 19% | 4.7 → 3.8 km | 42 → 38% | 7.6 → 0.2 km | new route |
| Lüneburg–Amelinghausen | 20.7 → 22.8 | 62 → 35% | 5.6 → 2.0 km | 21 → 33% | 0 | new route |
| Vianden–Diekirch | 12.7 → 13.3 | 73 → 47% | 3.2 → 2.8 km | 17 → 25% | 0 | new route |
| Rathen–Bastei–Hohnstein | 8.8 → 9.0 | 36 → 30% | 1.1 → 1.0 km | 21 → 25% | 0 | new route |
| Como–Brunate–Bellagio | 33.0 → 38.7 | 84 → 33% | 14.8 → 3.1 km | 42 → 50% | 0.3 → 0.3 km | kept the first: 17% longer, ascent 1,590 → 2,037 m |
| Rotorua Redwoods–Blue Lake | 7.8 → 8.7 | 81 → 73% | 6.4 → 6.4 km | 29 → 42% | 0 | kept the first: no street metres saved |

Two further requests for Rotorua failed because a test point lay in the lake.

The search takes 0.2 to 1.4 s with local maps. Reading the maps over the internet is not measured.

**Offline prediction only:** no change for Bad Schandau, Lecco, Takao, Vienna and Portland. Some of these are already good, others exceed the network size limit. So the gain is not equal everywhere.

## Checks

- Node 22.22.3 build: 624 files, no failure. `npm test`: 2,789 tests, 2,770 passed, 18 skipped, 1 failed (known Phase 1 V2 committed-range check, also fails on main).
- Nine new tests cover the fork search, the map reader, the comparison and the planner step, including the rescue and every fallback.
- Route acceptance 10/10, research configuration check and `git diff --check` clean.
- Not run: iOS (no Swift change), a request with Gemini, physical iPhone, a direct comparison with a real ChatGPT and Komoot route.

## Next step: famous highlights (Phase 36)

- A three-day request searches at most 5 km beside the straight line. The Brocken lies about 8 km off the line Ilsenburg–Thale and is never offered.
- Places are ranked by the smallest detour, not by how well known they are. Wikidata language counts could rank them worldwide.
- The whole trip has at most three stops, on the server and in the app. Three days need more.

After that: compare with a real ChatGPT and Komoot route of the owner. Open owner decisions: where the maps are hosted for an iPhone test, and when the stack is merged. No raw tracks, map extracts, elevation tiles or keys are in Git.
