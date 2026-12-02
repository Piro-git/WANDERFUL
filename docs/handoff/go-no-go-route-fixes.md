# Go/no-go route fixes

- Branch `codex/go-no-go-route-fixes`, based on `origin/main` at `47533b4` (unchanged on 2026-12-02).
- [Draft PR #79](https://github.com/Piro-git/WANDERFUL/pull/79). Offline checks only; live acceptance remains open.
- Goal: address backend failures from the [18/25 go/no-go run](https://github.com/Piro-git/WANDERFUL/pull/71) against the [22/25 launch bar](../release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).

## Decision 2026-12-02: scope reduced to changes that are strictly safer than `main`

Three review rounds kept finding new P1s in two features. The lead therefore reduced this PR:

- **Removed:** the corridor backtracking metric (`reverse_corridor_length_v3`), the corridor-based hard `repeatedPath` check, the bike circuit retry (GraphHopper `round_trip` and circular reordering after a retracing ride), bike-loop planner recovery, the optional-retry rate-limit preservation that only served that retry, and their tests and fixtures. `backtrackingGeometry.js`, `circuitRouting.js`, `privatePlanningDiagnostics.js` and the design note are byte-identical to `main` (metric v2).
- **Narrowed:** the tool-argument repair turn applies only to a batch made entirely of `search_places` calls in a request with no required or user-named stops. That is the only case prompt #1 needed. Any other malformed call fails as on `main`.
- **Kept:** the loop-message precedence, the EN/DE copy and a guard that stops the opt-in application fallback or an earlier reviewed route from standing in for a failed batch carrying required or named stop semantics.

The PR body lists every remaining difference from `main` and why it is safe.

## Prompt status

| Prompt | Status in this PR |
| --- | --- |
| #1 · Lüneburg | Fixed offline: one repair turn for a malformed `search_places` batch. It spends no lookup and uses an existing selection slot. Illustrative cost ≈ €0.023 for that turn against a €0.044 typical plan. |
| #5 · Leipzig | **Still failing; post-launch.** Bike circuit retry removed. |
| #19 · Yosemite Valley | **Still failing; post-launch.** Metric back to `reverse_arc_length_v2`. |
| #8, #18 · Bastei, Lake Constance | Investigation only (iOS resolves the start via `MKLocalSearch`; schema 3 sends coordinates). Rerun on iOS. |
| #13 · Zermatt to Riffelsee | Investigation only: the hosted plan offered `foot`/`bike`/`car`; keep `foot` until a supported hiking profile is verified. |

## Post-launch: loop geometry design (#5, #19)

Exact-arc matching misses retraces that are rounded or offset by a few metres. The tried corridor heuristic (4 m, 40 m headings, 50 m runs) then rejected genuine alpine terrain. A future design should probably compare GraphHopper's mapped edge identity (way or edge IDs from path details) with elevation, not only planar proximity. Use the reviewers' adversarial cases as its acceptance set:

- **Must stay accepted:**
  - A 4.02 km alpine loop whose climbing legs are 3 m apart horizontally but separated in elevation. On `main` it measures 0 and returns HTTP 200; the corridor metric gave 0.500 and 422.
  - A one-way ascent with switchbacks (corridor 0.542), and a single hairpin (rejected by the corridor-based hard `repeatedPath`).
  - A requested summit spur return. On `main` it returns 200; the corridor metric gave 0.580 and 422.
  - Parallel paths 5.6 m apart, the bike and Yosemite controls, and published fixtures.
- **Must be rejected:**
  - A winding out-and-back retraced with a 2.5 m offset, including on a bike `round_trip` retry.
  - The rounded 7.5 km diagonal: 113 subdivisions out, one segment back, 6 decimals, offset by 0–3 m.
  - The 15.17 km asymmetric bike retrace.
  - A lollipop or shared stem above the 0.45 limit, and the Yosemite out-and-back.

Any new bike circuit retry needs the same geometry gate before it can return a loop.

## Offline checks (Node 22.22.3, 2026-12-02)

| Check | `origin/main` `47533b4` | Branch |
| --- | --- | --- |
| `npm ci --ignore-scripts` | Pass | Pass |
| `npm run build` | Pass (588 files) | Pass (588 files) |
| `npm test` | 2,492 passed, 0 failed, 18 skipped | 2,560 passed, 0 failed, 18 skipped |
| `node --test backend/quality-gates/routeAcceptance.test.js` | 10/10 | 10/10 |
| `node backend/scripts/configure-research-app.js --check` | Pass | Pass |

The five touched test files (160 tests) were also run against `main`'s planner, endpoint and copy sources. 37 tests fail there, which is expected: on `main`, the fallback or an earlier reviewed route was delivered without the mandatory stop, or the copy and repair turn are absent. The opt-in PostgreSQL suites were not rerun. After the revert their files are identical to `main`.

## Next

1. Review this reduced PR.
2. With separate approval, rerun #1 live and record turns, GraphHopper calls and latency.
3. Rerun #8 and #18 on iOS.
4. Decide on #13 after obtaining the hosted plan's profile list.
5. Complete #4 and a control prompt before scoring against 22/25.
6. #5 and #19 stay failing until the geometry design above exists.
