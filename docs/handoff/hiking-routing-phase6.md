# Hiking routing phase 6

- Branch `codex/hiking-routing-phase6` from `origin/main` at `4cabc8b`. Backend draft. Local checkpoint, no merge or deployment.
- Goal — reduce continuous road sections on interactive hikes while retaining destinations and distinguishing path class from mapped woodland.

## Decisions and limits

- On the first accepted hike after wish repair, complete road classes can trigger one more validated routing attempt. Trigger at 500 m of continuous street or 25% street overall. Locate a nearby mapped trail junction with two supporting ways. Only the routing provider can establish a connection. Keep the selected stops, wish coverage, local restrictions and existing route checks. No change for bikes, companions on wheels or private call-budget runs.
- Keep two route attempts in reserve. The optional work shares the existing lookup and routing budgets and has a nine-second ceiling. Reject extra distance or time over 15%, worse measured preferences and lost evidence. Require at least 5 percentage points less street, 10 points more path/track/bridleway or 3 more woodland samples for a forest request. Way class does not establish width, quietness or access.
- For an explicit forest preference, sample 24 equal-distance interval centres per path. Send one deduplicated, sorted batch of rounded positions (four decimals) to the existing public Overpass service with its normal failover. These positions still disclose approximate route locations. No prompt, user ID, ordered track or persistent sample storage. Only positive hits on mapped forest or wood support an estimate in the primary guide. Missing, stale, malformed or empty evidence leaves the wish open. The estimate is not tree cover or shade. Revised routes and variants do not inherit an earlier measurement.
- The recorded Ilsenburg to Brocken fixture has about 9.5% street share and a continuous street section of about 572 m. This checks detection only.

## Checks

Node 22 on both this branch and main. No credentials or paid routing requests. No iOS changes or Xcode checks.

- Backend `npm ci --ignore-scripts` and `npm run build` passed. `npm test -- --test-concurrency=2 --test-reporter=tap` passed 2,601 here and 2,588 on main. Both skipped 18 and failed only the existing historical diff check in `stagingPhase1V2DiffCheckEvidence.test.js` due to trailing whitespace in three landing evidence files. All 13 new tests passed. The task diff passes `git diff --check`.
- Root `node --test backend/quality-gates/routeAcceptance.test.js` passed 10/10 and `node backend/scripts/configure-research-app.js --check` passed on both.
- A temporary integration of drafts 1 through 6 matched the automatic Git merge tree for the tested source. Backend build and 543/543 selected tests passed across hiking, dynamic research, routing, guide, fallback and wish coverage.
- Keyless public Overpass probes did not return usable woodland data. Primary was overloaded, replica returned an error, regional diagnostics timed out or reported resource limits. Positive woodland estimates are fixture-tested only.

## Next

Fetch the branch and inspect its head. Before rollout, verify the bounded woodland query with known inside/outside points and measured public hikes on a working endpoint. Check latency, location disclosure and coverage. If the public service cannot meet the budget, evaluate a local OSM forest index. Compare actual routes and stops in Lüneburg and the Harz against the manual planning workflow. No claim of live improvement yet.
