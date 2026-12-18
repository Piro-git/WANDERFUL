# Hiking phase 13 — compare multi-day hikes

Local review draft on `codex/hiking-routing-phase13`, based on the integrated Phase 12 branch at `dc29a5c` including verified main `4cabc8b`. Continue on this task branch after fetching. No main merge or deployment.

## Decisions

- For interactive multi-day hikes with variants enabled, keep the reviewed primary and offer at most one complementary route. Try the resolved endpoints with all protected stops in order, then a smaller reduction or an additional sourced stop. Keep named destinations, approaches and stops serving fulfilled wishes. Recheck coverage, geometry, provider, bounds, conditions and duplicate paths as for other variants.
- No new model turn, search or provider. Extra routing attempts can consume more of the existing budget. A timeout, rejected alternative or missing budget leaves the primary available. No change to loops, day trips or cycling.
- Compare routes at least 500 m apart in length. Count 100 m of ascent like 1 km in the stage effort heuristic. Add measured street and repeated metres once more each, only for comparable evidence. Require a net saving for a shortcut. For an added stop, allow up to 35% extra distance and 35% extra effort. Also cap the cost difference including road and repeat penalties at 35% of primary effort. Prefer additional wish coverage, then lower cost. These are initial tuning values.
- The iOS cards and VoiceOver compare a strictly larger set of planned stops on the longer route. Omit climb differences when either ascent is unavailable. The comparison is transient. Each route keeps its own evidence. The alternative has no separate model review or overnight research. A planned stop does not verify a visit or a view.

## Checks

- Node 22.22.3 on branch and main with locked dependencies, build, full tests (concurrency 2), 10/10 route acceptance and research configuration checks. Branch 2,697 passed and main 2,588 passed. Both skipped 18 and failed only the historical committed-range whitespace check. All 34 variant tests passed, including synthetic planner runs and the two rounded Phase 12 distance/ascent pairs.
- iPhone 17 Pro simulator with signing disabled. Debug full unit run before final refinements ran 1,300 tests with three skips and the same four Keychain and StoreKit failures documented on the same main revision in Phase 11. Reused the iOS main baseline. All four existing variant UI tests passed. The two comparison unit cases cover both directions and missing data. The new German simulator test opens the compact detail and verifies both accessible labels.
- Simulator review exposed insufficient contrast on the green detail screen. The comparison notice now uses the foreground of each surface and keeps distance and ascent units with their values.
- Debug and Release simulator builds succeeded. Final focused rerun passed all 12 ResearchRouteVariantTests, the German multi-day flow and the existing accessibility-size disclosure test. Reviewed the synthetic card and detail screenshots. No full UI suite or signed device test.

## Next

- No Phase 13 live API calls, key access or Komoot comparison. With separate approval, run the two public Harz prompts through the full planner, compare street and retracing evidence, routing call counts, time and unresolved wishes for each path. Verify that comparable alternatives survive the remaining budget and area checks before tuning thresholds. No live result or provider coverage implied by the offline tests.
