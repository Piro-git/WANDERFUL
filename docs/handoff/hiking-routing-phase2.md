# Hiking routing phase 2

Local writer on `codex/hiking-routing-phase2`, based on `origin/main` at
`8237e9b`. Draft for review. Improve how dynamic hikes keep requested
highlights and choose between measured routes. Phase 1 (PR #95) is separate.

## Completed and decisions

- Prioritize named destinations and required categories in bounded selection
  and wish repair. A named stop can also satisfy a category. Extra-stop
  variants favor missing wishes. Preserve fulfilled wishes during route
  comparisons. Only a new requirement can displace a preference in a repair.
- Compare paved distance for forest or quiet hiking requests only with full
  surface coverage and without stroller or wheelchair companions. Surface
  does not establish forest cover, noise, scenery or access.
- Point-to-point hikes with more than 25% retracing or over 40% built ways
  or relevant paving can try one sourced junction within existing limits.
  Reuse mapped evidence first. Look near isolated stops only with spare
  budget. Keep the original unless the alternative passes validation,
  improves a weak share by at least five percentage points, respects the
  detour cap and preserves known evidence. No extra model turn or paid tier.

## Checks

- Node 22.22.3 on main and the branch. In backend, `npm ci --ignore-scripts`
  and `npm run build` passed (590 JS files each). `npm test` passed 2588
  and 2597 respectively, with 18 skips and the same one failure on both.
  `stagingPhase1V2DiffCheckEvidence.test.js` flags existing trailing spaces
  in three landing-site evidence files. All nine new offline tests passed.
- From the root on both, `node --test backend/quality-gates/routeAcceptance.test.js`
  passed 10/10 and `node backend/scripts/configure-research-app.js --check`
  passed. The staged diff passed `git diff --cached --check`.
- Clean local merge simulation with PR #95 at `a8ec8cd`. The combined backend
  built (592 files) and passed 121/121 tests across the six changed suites
  and hikingProviders. No live routing, keys, Xcode or production changes.

## Remaining and next action

Fetch the task branch and inspect its head before resuming. Compare identical
public waypoints around Lüneburg and in the Harz with authorized live providers
before rollout. Record retracing, surface coverage, distance and retained wishes.
The fixture results do not establish local route quality. Map tiles, multi-day
planning, the three-stop cap and provider defaults are unchanged.
