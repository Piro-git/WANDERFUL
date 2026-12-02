# Functional go/no-go results — V1, session 3 (2026-12-02)

Status: **in progress (partial checkpoint).** Final tally, verdict and cost table follow
when the run is complete.

Prompt list and bar: [FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
Earlier sessions: [2026-11-30](GO_NO_GO_RESULTS_V1_2026-11-30.md),
[2026-12-01](GO_NO_GO_RESULTS_V1_2026-12-01.md).

## Run facts

- Backend: production `backend-zeta-amber-69.vercel.app` serving main `47533b4` (PR #78),
  deployment `dpl_GfTTKH9zkGbQpULCnGQFcLaHPZWB`, READY since 10:29 UTC; checked read-only
  with Vercel `list_deployments`.
- Lane, request replay and deviations as in sessions 1–2 (personal test lane, Nominatim
  stand-in for Apple geocoding, no UI run). Mac on AC power with `caffeinate -dimsu`.
- First request 15:56:12 UTC.

## Results so far

| # | Prompt (short) | Result | Time (intent + plan) | Distance vs request |
| --- | --- | --- | --- | --- |
| 17 | Coastal walk from Lagos, ~2 h | ok | 8.2 + 34.3 = 42 s | 7.1 / 8 km (−11 %) |
| 18 | Gravel ride around Lake Constance, 60 km | error / wrong | 17.7 + 22.2 = 40 s | `422` start could not snap: anchor in the lake |
| 19 | 20 km day hike in Yosemite Valley | error / wrong | 5.3 + 20.9 = 26 s | `422` no acceptable loop (backtracking / detour) |
| 22 | Rennsteig, 3 days | clarification | 20.1 s | intent: no start or end; the app asks "Where should the route start?" |
| 1 | 15 km Rundwanderung ab Lüneburg | error | 11.6 + 11.6 = 23 s | `503 research_unavailable` (planner rejected a tool call) |
| 2 | Rundwanderung um Wernigerode, ~3 h | ok | 19.8 + 23.3 = 43 s | 10.3 / 12 km (−14 %) |
| 5 | 40 km Radtour ab Leipzig, flach | error / wrong | 16.9 + 31.0 = 48 s | `422` no acceptable loop |
| 8 | Sächsische Schweiz, Basteibrücke | error | 13.4 + 28.5 = 42 s | `429 rate_limited` (GraphHopper 429 during planning) |
| 11 | Easy 5 km walk in Central Park | ok | 10.2 + 21.8 = 32 s | 5.9 / 5 km (+17 %) |
| 14 | Half-day hike near Innsbruck with a hut | ok (partial) | 15.8 + 62.8 = 79 s | 13.6 / 14 km (−3 %); hut "not found in the map search" |

Lane requests used so far: 19.
