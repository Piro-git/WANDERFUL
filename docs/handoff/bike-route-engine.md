# Task handoff

- Task / branch: Bike Route Engine / `codex/bike-route-engine-design`
- Status: ready for review (Phase 0 done; Phase 1 and 2 backend done, merged with main 2026-11-19, not deployed)
- Last writer: local; handed off
- Goal: cycling-specific route engine focused on output quality, reusing existing routing, circuit shaping, access and quality-engine parts.

## Completed and decisions

- Design: `docs/BIKE_ROUTE_ENGINE_V1.md`. The owner chose touring, road and gravel first; MTB later.
- Phase 0 tooling: `backend/src/routing/cycling/bikeCharacter.js` (measured bike character),
  `backend/evaluation/bikeProviderCapabilities/probe.js` and
  `scripts/probe-bike-provider-capabilities.js` (GraphHopper capability receipt), 20 bike cases
  and bike medians per type in the route quality bench.

## Checks

- `npm test` in `backend/`: 2368 tests, 2350 passed, 0 failed, 18 skipped.
- `node scripts/run-route-quality-bench.js --dry-run --tag biking`: 22 cases are valid.
- Live provider probe ran on 2026-11-18 (14 calls); the receipt is in
  `docs/route-quality/bike-provider-capabilities-20261118/receipt.md`. Only the `bike` profile is
  available, there is no flexible mode/custom models (free package), all 13 path details are
  returned, and headed round trips give distinct loops.
- Bike baseline, part 1: 8 cases on the personal test lane (deployed code). 7 were routed. Report in `docs/route-quality/bike-baseline-20261118/`.
  The other 14 bike cases are not run yet (lane cap of about 10 per day).
- Phase 1 and 2 backend: `npm test`, 2383 tests, 2365 passed, 0 failed, 18 skipped (after the Phase 2 change). Earlier Phase 1 run: 2375 tests, 2357 passed, 0 failed, 18 skipped. iOS forwarding of bikeType is not done; no Xcode build was run (8.8 GB free disk).
- 2026-11-19 pre-merge review: merged `origin/main` (44 commits, incl. trail-preference foot
  routing). Conflicts in `circuitRouting.js`, `routing.js` and `campaignReplay.js` resolved: main's
  builtWays/point-to-point detour stays for walks; rides keep the bike selection on loops only.
  Bike-type words now ignore negations ("Rennrad, kein Gravel" is road; "Wanderung ohne
  MTB-Strecken" stays a walk), "Trekkingrad" counts as cycling and "Radweg" no longer does.
  Checked that the shipped app decodes research paths with extra bike details: its decoder reads
  only surface, road_class and hike_rating and ignores the other keys. `npm test`: 2391 tests,
  2373 passed, 0 failed, 18 skipped. Bench dry run: 22 bike cases valid.

## Remaining and next action

Decided: stay on the free GraphHopper plan for now; upgrade once the app has users.

1. iOS: decode `bikeType`/`bikeAssist` from parse-intent and forward them in the research request
   (`DynamicResearchPlanningClient.requestBody`). Needs an Xcode build and tests; check disk space first.
2. Review and merge, then rerun the 8 baseline cases against the deployed result (`--baseline docs/route-quality/bike-baseline-20261118/summary.json`).
3. Phase 3: round-trip fan with headings for loops without shaping targets, bike-network node shaping.
4. Run the remaining 14 bike baseline cases on the lane over the next days.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
