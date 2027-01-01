# Engine bench

Runs fixed itineraries through this checkout's routing engine without the planner model:
the Overpass access check of the stops, nearby path junctions for loop stops, then the circuit
router with the planner's route-call budget. The stops stay the same on every run, so a change
in the numbers comes from the engine or the map data, not from different model choices. It costs
no model quota.

Every value is a GraphHopper measurement or a closed state. Nothing here judges scenery, access
or safety, and the stops in `cases.json` illustrate typical planner choices; they are not verified
routes.

## Run

From `backend/`, with GraphHopper either through a local key file (gitignored, never printed) or
through the deployed backend's personal test lane:

```bash
node scripts/run-engine-bench.js --graphhopper-key-file <file with the key>
node scripts/run-engine-bench.js --remote <path to PersonalTest.xcconfig>
```

The route-call count includes the leg repair's alternative-route probes
(`createLegAlternativeProbe`). Provider billing and retries can use more credits than the
recorded probe count. The script waits and retries when the provider reports rate limiting.

`--remote` sends only the route calls to the deployed `/api/route`, which counts against that lane's
daily cap (shared with the personal iPhone build). It returns GraphHopper's simplified geometry, so
retraced shares can differ slightly from production. A run uses at most 5 route calls per case.

Compare with an earlier run:

```bash
node scripts/run-engine-bench.js --graphhopper-key-file <file> --label "after change" \
  --baseline evaluation/engineBench/results/<earlier run>/summary.json
```

Options: `--case <id>` and `--region <region>` (repeatable), `--limit <n>`, `--cases <file>`,
`--output <dir>`, `--overpass record|replay|live|off`, `--suite world`, `--resume <results dir>`.
The case and region filters apply before the limit. Use `--dry-run` to validate the selected
requests without credentials or provider calls.

A baseline comparison uses the same complete case set. For a baseline with recorded settings,
the case definitions, Overpass mode and provider mode must match as well.

## World suite

`cases.json` holds 13 German cases (region `europe-germany`). `cases-world.json` (`--suite world`)
holds 40 cases in seven regions: `europe-alps`, `europe`, `north-america`, `latin-america`, `asia`,
`oceania` and `africa-middle-east`, at least five each, across landscapes from high alpine to desert
canyon and urban fringe. Each case names its `region` and `landscape`; the report then compares the
regions by routed share and uses a measured street share to break ties. A partial run reports
provisional metrics. A remaining tie or unavailable tie-break data leaves the weakest region open.

The stop names, OSM ids and coordinates in both case files come from OpenStreetMap
(© OpenStreetMap contributors, ODbL) via Nominatim. They are fixed benchmark inputs, not verified
routes, trailheads or access claims.

The runner saves a checkpoint after each measured case. Sustained rate limiting pauses the run
and leaves the interrupted case pending. To continue, repeat the original case selectors,
Overpass mode and provider mode with `--resume <results dir>`:

```bash
node scripts/run-engine-bench.js --graphhopper-key-file <file> --suite world --overpass off \
  --resume <results dir>
```

Use the same provider account or deployment for comparable measurements.

For a fair comparison, run both suites with `--overpass off`: the German cases have stored Overpass
answers from days when public Overpass worked, the world cases mostly do not, and production meets
the same outage everywhere.

The report also gives `surface recorded in OSM`: the share of the route whose surface
OpenStreetMap records. It shows how densely the map is tagged where a case lies and explains
missing `streets + paved footways` values (unknown when a footway has no surface).

## Overpass answers

The engine's access and nearby lookups read public Overpass. Each case's answers are stored in
`overpass/<case id>.json` (gitignored) and reused, and the case is assessed at its recording time,
so the shaping hints stay the same between runs:

- `record` (default): stored answers are reused, missing ones are read and stored.
- `replay`: offline; a missing answer counts as an outage, as in production.
- `live`: always reads, never stores.
- `off`: simulates an outage for every request and skips stored answers.

A case recorded while Overpass was down has no stored answers and is routed without shaping hints,
as production would. Delete its file to record it again.

## Output

Each run writes `results/<timestamp>/` (gitignored): `report.md`, `summary.json` (usable as
`--baseline`), `results.json` (per case, without geometry or provider bodies) and
`checkpoint.json` (case outcomes and benchmark settings for `--resume`). Older runs can
serve as a baseline and a resumable run starts with the new checkpoint format.

## Compare hiking providers with fixed waypoints

Run from `backend/`. This separate comparison bypasses AI, access lookups, waypoint
repair and candidate selection. Each provider sees the same public coordinates
in the same order. No production service or private trip data is involved.

```sh
node scripts/compare-hiking-providers.js
node scripts/compare-hiking-providers.js --live --provider geoapify --provider graphhopper
node scripts/compare-hiking-providers.js --live --provider openrouteservice --case harz-ilsefaelle-brocken
```

The default is offline. Only `--live` reads the selected keys from the process
environment and consumes provider quota. Supply them through a local secret manager.
No credentials, raw responses or route lines belong in version control.

| Provider | Environment variable | Profile |
| --- | --- | --- |
| graphhopper | GRAPHHOPPER_API_KEY | foot |
| geoapify | GEOAPIFY_API_KEY | hike |
| openrouteservice | OPENROUTESERVICE_API_KEY | foot-hiking |

Repeat `--case` for selected hiking cases from either suite. Without a selection,
the two probes are a short Tiergarten path junction and Ilsenburg to Schierke
via Ilsefälle and Brocken. The CLI makes at most one call per provider and case,
without retries. Multiple waypoint pairs, route details and elevation can consume
multiple credits. A missing key, failed request or waypoint miss sets a nonzero exit code.

Each JSON line reports a case ID, provider, requested stop IDs and outcome. Offsets
cover start, ordered stops and end. The 100 m threshold applies to both the provider
waypoint and the actual line before rounding. For intermediate points the line check
uses the nearest approach, independent of visit order. Measured proximity alone
does not confirm a visit. Surface fractions are length-weighted using the returned
geometry. Missing or ambiguous classes remain unknown. Provider classifications
and geometry precision vary. The reverse-arc metric counts both traversals, and
may miss retracing on simplified lines. None of these metrics establishes forest
cover, access, difficulty, safety, scenic quality or a viable multi-day itinerary.

Data © OpenStreetMap contributors (ODbL). See [GraphHopper](https://www.graphhopper.com/),
[Powered by Geoapify](https://www.geoapify.com/) and
[openrouteservice by HeiGIT](https://openrouteservice.org/). Check applicable
terms and attribution before sharing results or enabling any profile in the app.
