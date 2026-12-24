# Hiking routing phase 3

Local writer on `codex/hiking-routing-phase3`, from main `8237e9b`. Draft for
review. Scope covers daily hiking stages and a supplementary MapKit trail layer.

## Decisions and limits

- Split a measured multi-day hike at existing vertices for the requested 2–30
  days (default two when no count is available). Balance distance plus 1 km
  equivalent per 100 m of ascent when the elevation series is complete.
  Within a quarter of a day's effort of the target, prefer a break within
  100 m straight-line distance of a fresh named hut or campsite. The UI shows
  geometry-derived distance, optional ascent and the selected section on the map.
  No overnight permission, access, reservation or lodging guarantee. Sparse or
  short paths get an explicit unavailable state. This does not route separate
  trips to accommodation, change the three-stop cap or resolve missing endpoints.
- The full map offers a switch for partial dashed OSM paths and tracks when the
  existing access queries yield real connected vertices. Keep the route separate.
  No extra map requests. Omit optional geometry before exceeding response limits.
  Saved routes preserve the day count and dated line records. Expired lines are
  ignored on reload. No key, paid service, database, deployment or main change.

## Public waypoint checks

- Local combined code with PRs #95 and #96, using the same fixed public stops
  as the earlier comparison. Both Geoapify and GraphHopper passed the 220 m
  Tiergarten segment. Ilsenburg via Ilsefälle and Brocken to Schierke gave
  24.21 km and 34.12% reverse arcs on Geoapify versus 20.18 km and 0.06% on
  GraphHopper. No improvement over the first candidate in this test. The app's
  stage function covered both complete Harz lines in three contiguous sections.
  No openrouteservice key available. No live AI or lodging verification.
- Overpass failed on both public cases, leaving no extra paths or junctions.
  A separate, small OSM map extract around Tiergarten yielded 17 lines with 179
  vertices in a local parser test. This extract is not a production fallback.
  © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
  [Powered by Geoapify](https://www.geoapify.com/) and [GraphHopper](https://www.graphhopper.com/).

## Checks

- Node 22.22.3 on main and branch. In backend, `npm ci --ignore-scripts` and
  `npm run build` passed (590 / 591 files). `npm test` passed 2588 / 2592,
  18 skipped on both and one identical failure in stagingPhase1V2DiffCheckEvidence
  from existing landing-site whitespace. Root `node --test backend/quality-gates/routeAcceptance.test.js`
  passed 10/10 and `node backend/scripts/configure-research-app.js --check`
  passed on both. Local three-phase merge simulation built and passed 125/125
  focused backend tests.
- Xcode 26.5, iPhone 17 Pro simulator, signing disabled. Debug builds
  for testing passed. Unit runs on main / branch were 1277 / 1283 with
  three skips each. Four shared failures were the installation keychain
  test (-34018) and three StoreKit tests. A fifth baseline-only failure
  was a missing SQL fixture in the temporary build archive. Including the
  unchanged migration resolved it on the branch. All six added unit tests
  passed. The first UI run exposed an overly narrow break window on a
  four-vertex route. The corrected split and the map switch passed on rerun.
- Release simulator builds passed on both. All five baseline UI checks and
  six branch UI checks passed, covering the route map, selected stops, stays,
  large text and the new stage-to-map interaction. No physical-device check.

## Next action

Fetch this branch and read this note before resuming. Verify the extra paths
on a healthy production-equivalent map source and compare openrouteservice
with the same public points when a key is available. Do not infer universal
trail coverage or better route quality from these samples.
