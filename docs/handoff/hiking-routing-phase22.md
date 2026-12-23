# Hiking phase 22 — measured highlight comparison, 2026-12-21

Backend draft on `codex/hiking-routing-phase22` following Phase 21 4af705b, including main 4cabc8b. No iOS change, deployment or merge.

- Compare one additional Phase 21 sequence before review for flexible interactive multi-day Geoapify/ORS hikes with spare capacity. Keep at least as many stops, all required and fulfilled stop identities in order, and all fulfilled wishes. Skip named trails, carried waterfall approaches, constrained call budgets and missing evidence. The regular review receives the selected route. Exclude the tested sequence from subsequent variant attempts.
- Compare unrefined measurements from the same provider. Reject missing or unreached stops, new condition areas, blocked routes, higher measured reverse overlap or longer street runs. Compare worst-case trial pavement with minimum baseline pavement, in both metres and share. Check climbing, duration, distance and trail evidence. Require forest estimates on both paths for an explicit woodland request. Unknown way classes cannot establish actual trail or forest coverage.
- Reserve two correction calls and leave one slot for normal refinement. Only the winner gets refinement. This can consume a slot otherwise available for a second shaping trial or an alternative. It does not optimize every sequence independently. An unavailable comparison keeps the existing selection.

## Public Harz test

Five authorized Geoapify attempts across two cases with different seeded initial choices. Four HTTP 200 responses. One comparison did not return a usable response in the allotted time. Replayed both cases offline with all four successful responses including the missing combination, same decisions. Fixed selection and review stubs, six public places from the local names archive, local junction archive. No live Gemini, ORS, forest lookup or field test. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

- Ilsenburg to Thale with mandatory Brocken. Kept Böser Kleef and Prinzensicht. The challenger with Elversstein and Großvaterfelsen had less reverse overlap but more pavement and a longer street run. Shaping changed 60.403 km to 61.523 km, retaining 9,743 m overlap and reducing the longest classified street run from 4,693 to 4,067 m.
- Free selection starting with Brocken, Elversstein and Großvaterfelsen. Switched to Elversstein, Ziegenkopfturm and Großvaterfelsen. Measured distance fell from 60.305 to 40.706 km and reverse overlap from 7,759 to 536 m. Paved fraction fell from at least 56.5% to at most 52.2%. The longest classified street run was still 7,318 m. The Brocken was optional in this case. This is not a controlled comparison of model performance.

Next evaluate ordinary prompts with real selection and review, including whether shorter routes still match requested daily effort and whether unknown data suppress useful alternatives.

## Verification

Node 22.22.3 locked install, 94 focused tests, 10 route acceptance tests, research configuration and staged diff check passed. The first build flagged two unchanged staging tests under high load. Both individual syntax checks passed and the repeated build passed all 612 files. Backend 2,726 passed, 18 skipped and one known historical stagingPhase1V2DiffCheckEvidence failure. No fresh main suite or iOS build in this backend draft. Repeat branch and main checks before merge.
