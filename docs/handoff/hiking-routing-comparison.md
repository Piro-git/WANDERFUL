# Hiking provider comparison

- Branch `codex/hiking-routing-comparison`, based on `origin/main` at `8237e9b`.
- Status in progress, local writer. Goal is to compare practical hiking routes with identical public waypoints and no paid subscription.

## Completed and decisions

Added an offline-by-default comparison in the existing engine bench. It keeps
all input stops and reports route length, waypoint and line offsets, surface
coverage and exact reverse-arc share. See the engine bench README for use.
No production traffic, routing contract, database, app or provider configuration changed.

Live comparisons used public OpenStreetMap points only, GraphHopper foot
and Geoapify hike. Eight cases each, with the two default probes repeated to
check the additional route-line test. Other cases were Schierke quiet forest,
Ilsenburg to Schierke direct and via Ilsefälle, Lüneburg town loop,
Chamonix Lac Blanc and Yosemite Mist Trail. These are isolated raw routing
requests without Wanderful's additional candidate selection or loop repair.

- Both routed the Tiergarten path test over 220 m with the middle junction on the line.
- Ilsenburg via Ilsefälle and Brocken to Schierke returned 20.18 km and 0.06%
  retracing on GraphHopper versus 24.21 km and 34.12% on Geoapify.
- Both exceeded the waypoint limit at Lac Blanc. Geoapify placed the Yosemite
  stops closer but returned a fully retraced line. Do not select on stop offsets alone.
- Keep provider selection open. Surface classes are not evidence of forest cover.
  © OpenStreetMap contributors, GraphHopper and [Powered by Geoapify](https://www.geoapify.com/).

## Checks

Node 22.22.3 on unchanged main and branch, in that order.
- In backend, npm ci --ignore-scripts and npm run build passed (590 / 593 files).
- npm test passed 2588 / 2595, skipped 18 on each and failed the same one on each.
  stagingPhase1V2DiffCheckEvidence.test.js checks a historical commit range.
  Three pre-existing trailing spaces in landing-site evidence fail git diff --check.
- All seven new tests passed. CLI dry run listed six checks without credentials.
- node --test backend/quality-gates/routeAcceptance.test.js passed 10/10 on both.
- node backend/scripts/configure-research-app.js --check passed on both.
- No iOS change or Xcode run. No full AI planner or physical-device acceptance.

## Remaining

openrouteservice foot-hiking is covered by fixtures only pending a Standard key.
Next compare it on the same cases. Before commercial rollout, confirm usage terms,
privacy and attribution. Runtime provider support, itinerary preservation, actual
daily stages and MapKit trail overlays remain separate steps.
Fetch this branch and read this handoff before continuing.
