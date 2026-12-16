# Hiking routing phase 1

Branch `codex/hiking-routing-phase1` from `origin/main` at `8237e9b`. Local
writer, draft for review. The separate comparison branch is not a dependency.

## Completed and decisions

- Added server-side openrouteservice foot-hiking and Geoapify hike for dynamic
  hikes. GraphHopper is the default. One provider measures all candidates for
  each request. The server verifies the selected service, waypoint approaches,
  statistics, retracing and hard limits. GraphHopper-specific repairs remain
  separate. See [configuration and rollout](../../backend/README.md#hiking-directions-in-dynamic-planning).
- iOS advertises `hiking_providers`, keeps provider identity in saved variants,
  the guide, route details and GPX, and requests consent version 3. Older app
  builds keep their original response. Update the server first.
- No production configuration, paid plan, database or main branch changes.
  The basemap, research strategy, stop count and daily staging are unchanged.

## Checks

- Node 22.22.3 on main and the branch. In backend, `npm ci --ignore-scripts`
  and `npm run build` passed (590 and 592 JS files). `npm test` passed 2588
  and 2603, with 18 skips and the same one failure on both. All 15 new
  offline checks passed, including consecutive capable and legacy requests.
  `stagingPhase1V2DiffCheckEvidence.test.js` reports existing trailing spaces
  in three landing-site evidence files outside this task.
- From the root, `node --test backend/quality-gates/routeAcceptance.test.js`
  passed 10/10 and `node backend/scripts/configure-research-app.js --check`
  passed on both.
- Xcode Debug build-for-testing and Release build passed on both for the iPhone
  17 Pro simulator. TrailMindTests ran 1277 / 1279 tests with two skips each.
  The same three StoreKit tests failed on both (catalog unavailable and two
  notEntitled failures). The initial main HTTP contract failure passed after
  installing the local mock server dependencies and rerunning that test.
- All ten matching UI tests passed on both (variants, guide story, wish
  coverage, onboarding and permission). Seven additional DynamicEvidence UI
  tests passed on main only. No physical-device test.
- Live Geoapify hike via the new adapter and shared route evaluator with
  public points only. Lüneburg Tiergarten passed at 220 m with one via point.
  Ilsenburg via Ilsefälle and Brocken to Schierke passed at 24.21 km with
  34.12% reverse-arc share, just below the point-to-point limit of 35%.
  A gap in step metadata on the second leg is now covered by a regression
  test. The complete line stays intact, unknown intervals remain unclassified.
  © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
  [Powered by Geoapify](https://www.geoapify.com/).

## Remaining

Test the openrouteservice adapter with public, non-personal points and a fresh key
before selecting an alternative for users. Confirm the [HeiGIT terms](https://account.heigit.org/info/tos),
[Geoapify terms](https://www.geoapify.com/terms-and-conditions/), privacy disclosures
and quota for the intended use. The openrouteservice integration has offline coverage only. No full live
AI plan or evidence of better forest coverage in this phase. Fetch the task branch and
read this note before continuing.
