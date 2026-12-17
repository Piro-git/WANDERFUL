# Hiking phase 10 — reliable named stops

Branch `codex/hiking-routing-phase10` started on verified main `4cabc8b` and includes the required Phase 9 archive work through `abc442b`. Review the delta against Phase 9. Draft only. No live credentials, cloud provisioning, production change or database write.

## Changes and boundaries

- Added an optional independent name archive from the existing places export. It shares the range reader and publication checks with junctions. See [operator instructions](../../scripts/osm-junctions/README.md). Name publication and consumption are off by default. Local test data is outside Git.
- Interactive hikes retain the primary regional database. The archive can match OSM identities within the existing radius when the primary is unavailable. It checks spelling, radius, duplicates across tiles, source age and checksums. Missing or unusable data leaves other providers available. A name match alone never establishes access or a visit.
- The ordinary Geoapify name lookup for interactive hikes now inspects up to 20 results in one request. A loose prefix, saturated page or conflicting identities cannot confirm a stop. The model still proposes names, the existing planner checks the route. Phase 5 is needed for automatic insertion when the model omits a requested name. This branch does not expand the 20 km search radius, three intermediate stops or multiday staging.

## Checks on 2026-12-17

- Node 22 on main, branch and a temporary merge of all ten drafts. Locked install, build, full backend tests with concurrency 2, ten route acceptance tests and research configuration checks. Passed 2,588 on main, 2,620 on this branch and 2,690 combined. Each skipped 18 and failed only the known historical whitespace assertion in `stagingPhase1V2DiffCheckEvidence.test.js`. Task diff clean.
- All ten new backend tests and 13 Python tests passed. Workflow YAML parsed locally. No live Geoapify, Gemini, openrouteservice, R2 or Actions run. No iOS change or device check.
- A combined planner replay used the public Ilsenburg to Brocken route fixture. The simulated model selected only the viewpoint. With the regional name archive and the existing Phase 5 logic, the required Ilsefälle were added to the routing request. The recorded path passed within 14.3 m. This checks stop handling with recorded geometry and simulated selection and review. It does not measure live routing quality.
- Verified checksums on three Geofabrik extracts (Niedersachsen, Sachsen-Anhalt, Thüringen) from 2026-12-16 21:21:18 UTC. The normal places export produced 108,474 rows. The name archive retained 108,351 records in 866 tiles. Binary size 4,835,447 bytes plus 71,173 bytes for the manifest. In-memory HTTP 206 replay read 308,927 bytes for the Brocken including the manifest. Both Ilsefälle spellings then reused cached chunks. The local sample in the original workspace output directory expires seven days after the source timestamp. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0.
- The archived data resolved Brocken, Ilsestein, Obere Zeterklippe, Ilsefälle, Lüneburger Kalkberg, Lüneburger Wasserturm and Großer Beerberg. Brockenblick was ambiguous. Tiergarten alone did not identify the nature reserve. The full name Lüneburger Ilmenauniederung mit Tiergarten did. The local OSM extract also contained a same-name electrical cabinet. The shared OSM and Geoapify name matchers now exclude substations and street cabinets when tagged.

## Next

Review the draft stack and test named stops against the actual hosted archive and live planner before rollout. Confirm that the short name of a large area prompts an appropriate clarification or obtains an independently verified trail entrance, without routing to arbitrary area centers. Keep regional refresh and production settings disabled until separately approved.
