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

Route calls include the leg repair's alternative-route probes (`createLegAlternativeProbe`), which
GraphHopper counts as 2 credits each; a plain route costs 1. The free plan also limits credits per
minute, so the script waits and retries a rate-limited call.

`--remote` sends only the route calls to the deployed `/api/route`, which counts against that lane's
daily cap (shared with the personal iPhone build). It returns GraphHopper's simplified geometry, so
retraced shares can differ slightly from production. A run uses at most 5 route calls per case.

Compare with an earlier run:

```bash
node scripts/run-engine-bench.js --graphhopper-key-file <file> --label "after change" \
  --baseline evaluation/engineBench/results/<earlier run>/summary.json
```

Options: `--case <id>` (repeatable), `--limit <n>`, `--cases <file>`, `--output <dir>`,
`--overpass record|replay|live|off`, `--suite world`, `--region <region>` (repeatable), `--resume <results dir>`.

## World suite

`cases.json` holds 13 German cases (region `europe-germany`). `cases-world.json` (`--suite world`)
holds 40 cases in seven regions: `europe-alps`, `europe`, `north-america`, `latin-america`, `asia`,
`oceania` and `africa-middle-east`, at least five each, across landscapes from high alpine to desert
canyon and urban fringe. Each case names its `region` and `landscape`; the report then compares the
regions, and its weakest region (fewest routed cases, then the most street) is the one to improve,
not the median.

A world run needs up to about 400 GraphHopper credits, close to the free plan's 500 a day. When the
daily credits run out the run stops after the case that hit the limit, keeps everything measured
before it, and continues the next day with `--resume <results dir>`.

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

A case recorded while Overpass was down has no stored answers and is routed without shaping hints,
as production would. Delete its file to record it again.

## Output

Each run writes `results/<timestamp>/` (gitignored): `report.md`, `summary.json` (usable as
`--baseline`) and `results.json` (per case, without geometry or provider bodies).
