# Guide benchmark — baseline 2026-11-06

`scripts/eval/guide_benchmark.py <PersonalTest.xcconfig> scripts/eval/guide_cases.json <out-dir> [case-id …]`
runs each case against the personal test lane (each run uses one of the lane's 10 daily
research requests) and scores only measured facts: route accepted, mapped stops reached,
expected kinds/names among reached stops, street share (GraphHopper `road_class`), distance,
time. Bodies mirror what the iOS app sends today (labels such as "Views").

Production `d118fd4`, OSM copy: Niedersachsen, Sachsen-Anhalt, Thüringen.

| Case | Result | Notes |
|---|---|---|
| harz-brocken-p2p | ❌ 503 `research_unavailable`, 79 s | Route attempt 2 was accepted, then the Gemini quality review failed validation (`invalid_quality_review`, `planner_quality`; quality 20 s, current information 26 s) and the route was discarded. Same prompt routed on 2026-11-04. |
| harz-radau-loop | ✅ 55 s, 9.8 km (target 12), +360 m, 9 % streets | Radauwasserfall + Molkenhaus |
| thale-bodetal-p2p | ✅ 60 s, 13.9 km, +580 m, 22 % streets | Wilhelmsblick, Prinzensicht, Weißer Hirsch — not the well-known Roßtrappe / Hexentanzplatz |
| heide-wilsede-loop | ❌ 422 `research_no_acceptable_route`, 21 s | `required_place_unresolved`: two OSM nodes named "Wilseder Berg" (viewpoint + peak, ~60 m apart) are treated as ambiguous |
| stubai-waterfall-loop | ❌ 422 `research_budget_exhausted`, 33 s | Outside the OSM copy: no places |
| yosemite-waterfall-loop | ❌ 503 `research_unavailable`, 32 s | Outside the OSM copy |

**2 of 6 cases produced a route.** Findings were passed to the parallel threads
"Wanderführer 1" (never discard an accepted route; honest answer for unresolved must-visit
places) and "Wanderführer 2" (merge same-name nodes that are the same object).
