# Task handoff

- Task / branch: Bike Route Engine / `codex/bike-route-engine-design`
- Status: in progress (Phase 0–2 backend merged to main via PR #29 and deployed 2026-11-19 as `a2abc76`; Phase 3 open)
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

- Post-deploy rerun 2026-11-19 (personal lane, deployed `a2abc76`), report in
  `docs/route-quality/bike-after-phase2-20261119/`: 5/8 routed (baseline 7/8). Utrecht, Münster
  and Salzburg failed with `research_no_acceptable_route`; the production logs show the model's
  stops 140–660 m away from any bike-routable way (`waypoint_snap_exceeded`,
  `waypoint_not_reached`), plus one 92 % out-and-back. That is before the bike selection runs.
  No `malformed_geometry` appeared, so the new details pass the contracts. Guildford, Potsdam and
  Banyoles returned the identical routes as the baseline: the bike selection did not act, as
  expected for loops without shaping targets (Potsdam gravel: 3 % firm unpaved, 36 % retraced).
  Dresden: streets 49 % → 22 %, smooth asphalt 97 %. One run per case cannot separate the
  failures from model variance.

## Remaining and next action

Decided: stay on the free GraphHopper plan for now; upgrade once the app has users.

1. iOS: decode `bikeType`/`bikeAssist` from parse-intent and forward them in the research request
   (`DynamicResearchPlanningClient.requestBody`). Needs an Xcode build and tests; check disk space first.
2. Done: merged, deployed and rerun (see above).
   Branch `codex/bike-unreachable-stops` (not deployed): when a ride's optional stop is off the
   bike network (`waypoint_snap_exceeded`, `waypoint_not_reached`, `place_approach_too_far`) and
   nothing is accepted yet, the circuit router routes the same itinerary once more without it,
   before the model is asked again. Required stops are never dropped; a loop keeps at least two
   stops; loops with shaping targets keep their circuit candidates; walks are unchanged. Tests in
   `backend/test/bikeUnreachableStops.test.js` (2 of 3 fail on the old code). A retry that
   still fails keeps reporting the left-out stop as unreached, so the model does not pick it again,
   and names the stops of that measurement (`measuredPlaceIds`, Greptile review).
   Merged with main after PR #32. `npm test`: 2400 tests, 2382 passed, 0 failed, 18 skipped.
   Merged and deployed as `9ecd4b9`. Rerun 2026-11-20 (`docs/route-quality/bike-after-pr33-20261120/`):
   0/3 routed. Utrecht ran out of place resolutions before routing; Münster's single stop was 139 m
   off the bike network (a loop keeps two stops, so no trim) and then timed out; Salzburg's stops were
   139–531 m off. Next: route a ride to the nearest bike-routable point of a stop and report the
   remaining walk honestly, instead of rejecting stops more than 100 m away.
   Branch `codex/bike-stop-approach` (not deployed): a ride's stop 100–400 m off the bike network is
   routed once more to the point where GraphHopper itself joined it to the network (`snapped_waypoints`),
   before any stop is left out. The stop is never reported as reached: `stopVisits` names
   `targetKind: bike_network_point`, that point and the straight-line distance, plus a limitation.
   Opt-in only: the request field `clientFeatures: ["bike_stop_approach"]`, because the shipped app
   rejects any stop more than 100 m from the route. The new app sends it for rides, checks the point
   and the distance, and shows "The ride reaches the nearest rideable point, N m from this stop in a
   straight line". Bench: `--client-feature bike_stop_approach`. `npm test`: 2404 tests, 2386 passed,
   0 failed, 18 skipped. iOS: DynamicResearchPlanningClientTests and RoutePlanningEvidenceTests 40/41;
   the one failure, `testNativeConditionCardsRenderAtStandardAndAccessibilitySizes`, crashed with a
   signal trap in a cloned simulator and its serial rerun could not start (simulator service died); it
   renders condition cards this branch does not touch. After deploy: rerun Münster and Salzburg with
   the flag; Utrecht's resolution budget is a separate issue.
   Review fixes (Greptile): wish coverage no longer counts a stop reached only at its bike-network
   point as a met wish; it is reported `not_on_route` / `routing_failed` with its measured distance and
   is not offered again as a repair. Saved routes re-check a stored approach: the route must be a ride
   and the point must lie on the saved path. `npm test`: 2405 tests, 2387 passed, 0 failed. iOS
   (DynamicResearchPlanningClient, SavedRouteStore, WikimediaCommonsPhotoResolver, RoutePlanningEvidence):
   113 passed, 1 failed. The failure is the existing `testNativeConditionCardsRenderAtStandardAndAccessibilitySizes`,
   which crashes on a SwiftUI environment value its host does not inject; that view is untouched here.
   Merged as `4e5178b` and deployed. Rerun with the flag (`docs/route-quality/bike-after-pr34-20261120/`):
   Münster and Salzburg both routed (55.3 km, 66.5 km). Salzburg was accepted on the network-point retry
   of the same stops; Münster's single-stop loop retraced itself, the model then added stops.
   Next: the iOS app needs a build with this branch's client change to get the behaviour in the app;
   Utrecht's resolution budget; Phase 3 round-trip fan for single-stop loops.
   Utrecht (branch `claude/utrecht-routing-budget`): the production log of the 2026-11-20 run showed
   `diagnosticBudget: resolutions 3/3` with 2 places already found and 0 routes. A fourth
   `resolve_named_place` ended the whole plan. A model lookup (search or name resolution) past its
   budget now returns `lookup_budget_exhausted` as tool feedback, with the instruction to route with
   the places already found; the diagnostic budget stays recorded if the plan still fails. A required
   name skipped this way is never invented. Review fix: the model marks names required by default, so
   only a name the user gave (`mustVisitPlaces`) stays a requirement, reported `not_checked` /
   `not_searched` (not a source outage); a model-chosen name is simply not added and cannot block the
   plan. With both lookup budgets spent the model is offered only `route_itinerary`. `npm test`: 2415
   tests, 2397 passed, 0 failed. Next after deploy: rerun Utrecht on the lane.
   iOS bike forwarding (PR #39, branch `claude/ios-bike-type`): the app decodes `bikeType` and
   `bikeAssist`, keeps them in `IntentUnderstanding`, and sends supported values in the research
   intent for rides. With no supported bike type, the backend derives it from the prompt.
   The merge with main preserves the stop-free loop capability from PR #49. The regression
   test validates a decoded gravel e-bike intent and checks both bike fields and both cycling
   capabilities in the encoded request. Verification on the merged branch passed 63 selected
   iOS simulator tests and 2,437 backend tests (18 skipped). The backend build passed.
3. Phase 3: round-trip fan with headings for loops without shaping targets, bike-network node shaping.
   Branch `claude/bike-loop-repeat` (not deployed), first step of the round-trip fan: Utrecht and
   Copenhagen were accepted with 37 % of the ride retraced, because a ride loop has no bike-network
   shaping targets and the circuit router kept the first accepted route. Now an accepted ride loop that
   retraces more than 25 % uses a spare route call (same rule as before: two calls stay reserved) for
   GraphHopper's `round_trip` from the start (seed 11, target distance), but only when the user named no
   place, wish or required stop, because it leaves out the planner's stops, and only for a client that
   sends `clientFeatures: ["stop_free_loop"]` (review fix: the shipped iOS app rejects a loop without
   places, `DynamicResearchPlanningClient.swift` `!places.isEmpty`). The app needs that change and the flag
   before riders see the round trip; the bench measures it with `--client-feature stop_free_loop`. Next comes the same stops in
   circular order around the start, leaving and returning across the widest empty sector. A repair replaces
   the kept ride only when it retraces at least 10 points less and surface, traffic, pushing and climb are
   each no worse by more than one step. A failed repair never touches the kept ride. The round trip runs
   all the usual checks; only the start and the return to it are checked as snaps, because GraphHopper
   may also report its generated points (live count still unconfirmed). Walks are unchanged. Tests:
   `backend/test/bikeLoopRepeatRepair.test.js` (incl. a whole-planner test with and without the flag). `npm test`: 2434 tests, 2416 passed, 0 failed, 18 skipped.
   Not done: headings, several seeds. After deploy, rerun Utrecht and Copenhagen on the lane.
4. Run the remaining 6 bike baseline cases on the lane (be-oudenaarde-road-60, us-boulder-road-60,
   de-freiburg-gravel-45, nl-arnhem-gravel-50, uk-hathersage-gravel-40, us-fairfax-gravel-35).
   2026-11-21 run on production `8ed316b` (`docs/route-quality/bike-after-pr38-20261121/`): 6/9 routed.
   Confirmed from the original invocation that `--client-feature bike_stop_approach` was enabled
   and the run used `web_and_map`. The offline dry run built valid requests for all nine cases.
   Utrecht now routes (40.16 km, 37 % repeated). Failures: harz-bike-loop (MTB) rejected 5x as
   `malformed_geometry`, likely a validation/exception on our side hidden by the catch-all in
   `evaluateLLMRouteCandidateV1`. Keswick: stop snap 164/282 m plus `access_evidence_conflict`.
   Bergamo: stop snap 351/272 m, soft distance, backtracking 0.47 > 0.45.
5. Make the real cause behind `malformed_geometry` visible (Harz MTB) and fix it.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.

## 2026-11-21: iOS opts in to stop-free ride loops

- PR #49 consolidates PR #47. Bike loops send `stop_free_loop` alongside `bike_stop_approach`.
  The client requires an explicit empty visits list for a stop-free loop and verifies the
  geometry, endpoints and constraints. The iOS regression fixture uses the same required
  research validation as the app request.
- Equal bearings count as a zero-width sector when trying a circular stop order. The backend
  planner fixture verifies that an opted-in round trip keeps both stops and stop visits empty.
- Measurement after PR #44 with both flags: Utrecht repeat 36.6 % → 22.3 %, Copenhagen 36.6 % → 2.3 % (one run each; see `docs/route-quality/bike-after-pr44-20261121/report.md`).
- Before consolidation, all DynamicResearchPlanningClientTests passed. The broader iOS suite
  reported the same seven failures on this PR and its unchanged baseline (coordinator, planner
  hiking notices, StoreKit).
- After consolidation, the backend build passed and 2,437 tests passed with 18 skipped.
  All 103 selected iOS simulator tests passed on Xcode 26.5 (research planning client,
  localized route copy, saved routes).
