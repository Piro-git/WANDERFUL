# Task handoff

- Task / branch: Bike Route Engine / `codex/bike-route-engine-design`
- Status: in progress (Phase 0)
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
- Not run: the bench baseline. There is no local Gemini key, and the personal test lane is capped at about 10 research requests per day.

## Remaining and next action

1. Owner decision: keep the free GraphHopper plan (quality through candidates, gates and ranking)
   or upgrade it for flexible mode (custom models per bike type).
2. Run the bike bench baseline (`--tag biking`), either locally with keys or on the remote lane across several days.
3. Phase 1: typed bike routing (intent `bikeType`, profiles, custom models, path detail allowlist,
   bicycle-aware nearby targets and majorRoads allowlist).

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
