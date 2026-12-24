# TrailMind Backend

Outdoor-evidence architecture, import operations, trust semantics, and the versioned corridor contract are documented in [docs/outdoor-evidence.md](docs/outdoor-evidence.md). The least-privilege PostGIS application contract is documented in [docs/outdoor-research-runtime-read-boundary.md](docs/outdoor-research-runtime-read-boundary.md).

Minimal backend for TrailMind intent parsing and secure route-engine access.

The backend exposes:

- `POST /api/parse-intent` for AdventureIntent-compatible prompt parsing.
- `POST /api/app-attest/challenge`, `/register`, and `/route-session` for installation verification.
- `POST /api/route` for a strictly validated GraphHopper routing request.
- `POST /api/llm-plan-route` for disabled-by-default natural-language planning backed by one structured model call, bounded GraphHopper geocoding, and verified GraphHopper routes.
- `GET /health` for a fast, provider-independent liveness response.
- `GET /healthz` for the zero-dependency production liveness contract
  (`/health/live` remains a compatibility alias).
- `GET /readyz` for a coarse cached readiness state (`/health/ready` remains a
  compatibility alias). It never returns dependency names or errors.

The route endpoint proxies real GraphHopper results; it does not invent geometry, distance, duration, elevation, safety, scenic quality, water availability, trail status, camping legality, weather, POIs, navigation, accounts, or persistence. See [Route API contract](docs/route-api.md) and [natural-language planning contract](docs/llm-route-planning.md).

## Environment

Gemini is the primary provider. Set your Google API key only in the backend environment:

```sh
export GOOGLE_API_KEY="your-google-api-key"
export GOOGLE_MODEL="gemini-3.8-flash"
export AI_PROVIDER="google"
```

`gemini-3.8-flash` is the default Google model used by this backend when `GOOGLE_MODEL` is not set.

OpenRouter remains supported as an optional fallback/alternate provider:

```sh
export OPENROUTER_API_KEY="your-openrouter-key"
export OPENROUTER_MODEL="openai/gpt-4o-mini"
export AI_PROVIDER="openrouter"
```

If neither `GOOGLE_API_KEY` nor `OPENROUTER_API_KEY` is set, intent parsing fails closed with `configuration_unavailable`. A deterministic local/test fixture is available only when both conditions below are explicit:

```sh
NODE_ENV=development
INTENT_ALLOW_DETERMINISTIC_MOCK=true
```

`NODE_ENV=test` is also accepted for automated tests. Production never enables the fixture, even when the flag is present. Fixture responses report `parserSource: "localRuleBased"`; only genuine Google/OpenRouter success reports `remoteAI`.

Provider execution shares one deadline across the response and any retry. Google intent has at most one retry for an early network failure or HTTP 502, 503 or 504. The metered private verification lanes keep a single attempt. `INTENT_PROVIDER_TIMEOUT_MS` defaults to 24000 and accepts 1000–30000 milliseconds. It must remain at least one second below `INTENT_GLOBAL_LEASE_TTL_SECONDS`; invalid combinations fail closed. `INTENT_PROVIDER_MAX_RESPONSE_BYTES` defaults to 65536 and accepts 1024–262144 bytes. The streamed byte count remains authoritative when `Content-Length` is absent or inaccurate.

Secrets should live in `backend/.env`, which is ignored by git.

GraphHopper and App Attest configuration is documented in `config.example.env`. Keep `GRAPHHOPPER_API_KEY` only in the backend environment. To use route or intent endpoints locally without App Attest, explicitly set `ROUTE_ALLOW_INSECURE_LOCAL_ROUTING=true` and `INTENT_ALLOW_INSECURE_LOCAL_PARSING=true` with `NODE_ENV=development`. The in-memory App Attest repository also requires the separate `APP_ATTEST_ALLOW_IN_MEMORY=true` opt-in. Production refuses App Attest, route-session, routing, and remote-intent traffic unless a shared durable repository is injected; see [the datastore decision](docs/app-attest-durable-storage.md).

The ordinary GraphHopper runtime performs no automatic retry. Successful response bodies are streamed under `ROUTE_PROVIDER_MAX_RESPONSE_BYTES` (2 MiB by default; 8 MiB hard maximum), while provider-error bodies use the separate smaller `ROUTE_PROVIDER_MAX_ERROR_RESPONSE_BYTES` ceiling (32 KiB by default). A numeric `Content-Length` above the applicable ceiling is rejected early, but the bytes actually read remain authoritative for missing, malformed, chunked, compressed, or misleading headers. Oversized and malformed successful bodies never reach route decoding. Production preflight also caps the product of this ceiling, admitted request concurrency, and research-provider concurrency at 64 MiB of simultaneously admitted raw response bytes; operators must lower concurrency before raising the per-response ceiling.

One process-local circuit is shared by the shipping route and outdoor-adventure handler composition. It opens after `ROUTE_PROVIDER_CIRCUIT_FAILURE_THRESHOLD` consecutive provider-health failures (3 by default), stays open for `ROUTE_PROVIDER_CIRCUIT_OPEN_MS` (30 seconds by default), admits exactly one half-open probe, and performs zero provider fetch work for other open or half-open requests. Network failures, provider timeouts, provider 5xx responses, and malformed or oversized successful provider bodies count. Caller cancellation, local configuration/validation failure, provider 4xx rejection, no-route, flexible-mode, authentication/configuration, and rate-limit classifications are neutral. Local configuration or provider-authentication failure still makes standalone readiness false until a successful provider response, but does not alter the circuit failure counter. A successful settled response resets the closed circuit or closes a half-open probe; a failed probe reopens it, while an abandoned/cancelled probe reopens without adding a provider-health failure. Only coarse allowlisted state and reason transitions are logged. In the standalone runtime, an open or half-open circuit makes readiness false without blocking the half-open recovery path.

App Attest uses exact-pinned, Node 20-compatible dependencies: `cbor-x` for strict CBOR decoding, `asn1js` for the Apple nonce extension, maintained `pkijs` for standards-based X.509 path validation against the pinned Apple App Attestation root, and `pg` for parameterized PostgreSQL transactions and bounded connection pooling. Node's crypto APIs perform SHA-256, P-256 public-key handling, secure randomness, opaque-token hashing, and ECDSA verification. Dependency versions and audit results should be reviewed during normal backend upgrades rather than floated automatically.

## Hiking directions in dynamic planning

For schema 3 of `POST /api/llm-plan-route`, the server can select one hiking
service per request. Deploy the compatible backend before distributing an iOS
build that advertises `clientFeatures: ["hiking_providers"]`. Older servers
reject unknown features. Older clients keep using GraphHopper. Consent version
3 names the new recipients. Keep routing keys on the server.

| `DYNAMIC_HIKING_PROVIDER` | Profile | Server key |
| --- | --- | --- |
| `graphhopper` (default) | `foot` | `GRAPHHOPPER_API_KEY` |
| `openrouteservice` | `foot-hiking` | `OPENROUTESERVICE_API_KEY` |
| `geoapify` | `hike` | `GEOAPIFY_API_KEY` (also enables Geoapify Places) |

The recommended choice is `openrouteservice` for every hike. On 24 December 2026
it kept tours from A to B on signposted trails better than Geoapify. Loops first
repeated more of the way there, because their turns are planned on our own
walking network. The planner therefore sends points of the planned loop along,
about every 500 m and at most 21. On the same loops it then repeats as little as
Geoapify with fewer main roads. openrouteservice counts a request once whatever
its points. See `docs/handoff/hiking-routing-phase39.md`.

A loop over named places ("Rundtour über den Brocken") is measured over those
places first. A router often comes back the way it went, and the route check
rejects that. With openrouteservice and the walking network of
`DYNAMIC_HIKING_TERRAIN_ARCHIVE`, the planner then looks for another way for the
leg that repeats most and measures it with one more request. The better of both
stays. See `docs/handoff/hiking-routing-phase40.md`.

`DYNAMIC_HIKING_LOOP_PROVIDER` can still name another service for loops. Empty
means the same service for every hike. `GEOAPIFY_API_KEY` is only needed for
Geoapify itself.

openrouteservice assumes 5 km/h and ignores climbs. The server replaces its time
with the DIN 33466 formula: 4 km, 300 m up and 500 m down per hour, the longer
part plus half of the shorter one.

Use synthetic or public, non-personal waypoints for evaluation. Before
enabling a service for users, review the [HeiGIT terms](https://account.heigit.org/info/tos)
including restrictions on personal data, [Geoapify terms](https://www.geoapify.com/terms-and-conditions/),
privacy disclosures and the available quota. HeiGIT allows commercial use in the
free standard plan ([staff answer, 12 October 2026](https://ask.openrouteservice.org/t/8079))
and licenses results under CC BY-SA 4.0. What that means for saved routes and GPX
files, and whether a start point counts as personal data, is not settled. [Geoapify routing](https://apidocs.geoapify.com/docs/routing/)
charges additional credits for route details and elevation. A plan may measure
multiple candidates. Setting the switch back to `graphhopper` restores the
default for subsequent requests after configuration reload.

Only dynamic hikes with the capability use the switch. Cycling, trail running,
stroller and wheelchair requests, private replay and budgeted verification,
legacy planning and `/api/route` retain their existing provider. Keep GraphHopper
configured for those flows. The planner uses the same service for candidate
routes and alternatives. A selected service that fails or lacks its key
returns an error. GraphHopper-specific alternative searches and leg repairs
stay with GraphHopper. The owner-phone debug build retains its separate,
disclosed standard-route fallback.

The service receives ordered points and the instruction language. The planner
checks the returned geometry, waypoint approaches, repeated paths, statistics
and hard constraints. Heights of both services are averaged over about 225 m of
the way, and ascent and descent are the sums of the remaining changes. Missing
classifications remain unknown. openrouteservice reports primary and trunk
roads together as state roads; they count as `primary`. A segment under
construction rejects the route. The iOS map is still MapKit. Surface type
cannot confirm forest cover.

Run `node --test test/hikingProviders.test.js` in `backend` for offline checks.
For a live comparison, use the same public waypoints for each service. Check
the ordered stops, both endpoints, elevation, turns, any repeated segments,
the guide, saved variants and GPX credits. Never record request URLs or keys.

## Run Locally

The easiest safe local workflow is:

```sh
cd backend
npm test
npm run build
npm run start:local
```

`start:local` reads provider keys from the gitignored `backend/.env`, disables database/App Attest repository selection, enables the two explicit development-only authorization gates, and binds the server to `127.0.0.1` so it is not exposed to the local network. A Debug build running in iOS Simulator uses a non-secret placeholder session only for exact HTTP loopback URLs. Release builds, physical-device builds, HTTPS URLs, and non-loopback hosts always retain the App Attest path.

To use deterministic intent fixtures without an AI provider during local development, add `INTENT_ALLOW_DETERMINISTIC_MOCK=true` to the local environment. The insecure-local-parsing authorization flag does not enable fixture behavior by itself.

If `backend/.env` does not exist yet, copy `config.example.env` to `.env` and add the local `GRAPHHOPPER_API_KEY`. Never commit `.env`.

## Production admission and lifecycle

`npm start` is the standalone production entry point. It fails before listening unless the presence-only production preflight passes. The preflight requires `NODE_ENV=production`, an explicit release stage, exact `true`/`false` values for every controlled flag, production-safe local/in-memory flags, durable App Attest configuration, coherent request/authorization/database bounds, and the dependencies of every enabled capability. It prints only check identifiers, coarse capability states, and a ready/blocked decision; it never prints configuration values.

```sh
npm run ops:preflight
npm start
```

The standalone runtime requires `APP_ATTEST_DATABASE_URL`. When research or evidence is enabled, it additionally requires explicit, non-aliased runtime connection strings for each pool named in `config.example.env`. These URLs must be injected by the deployment platform; never place a value in a command or receipt. Source validation can reject missing or textually aliased URLs, but only staging grant/denial tests can prove database role separation.

Migrations are an operator-only responsibility and are never run by the application process.

`npm run db:migrate` requires an explicit `TRAILMIND_MIGRATION_POLICY` and
fails closed when it is absent or unknown. Use the named historical portable
command only for its local/public-PostGIS compatibility contract. The Supabase
command is the fail-closed Phase 1 operator entrypoint; it is intentionally
disabled until a reviewed live adapter supplies all ten admission, execution,
advisor, containment, and receipt phases:

```sh
npm run db:migrate:historical-portable-v1
npm run db:migrate:supabase-postgis-isolation-v2
```

Supabase isolated V2 is `001–007 + 009`; historical portable V1 is `001–008`.
The two ledgers are mutually exclusive. The raw migration runner is an internal
primitive. Supabase V2 refuses it without a bounded, single-use capability
issued inside the admitted operator state machine; `DATABASE_URL` plus a policy
environment variable cannot bypass that gate.

Migration output contains filenames only; connection strings and database records are never printed. Use `TRAILMIND_TEST_DATABASE_URL` only with a disposable dedicated database to run the real PostgreSQL integration suite.

The production server defaults to loopback on port 3000. Set `HOST` and `PORT` explicitly to match an approved ingress design. Node header, request, keep-alive, shutdown, header-count, readiness-probe, connection, statement, idle-transaction, and pool bounds are configurable only within the ranges enforced by preflight. On `SIGTERM` or `SIGINT`, the process marks readiness false, rejects late work before parsing or authorization, drains existing work, aborts it at the single shutdown deadline, closes sockets and owned pools, and reports only a coarse outcome.

`api/index.js` remains a bare serverless request-handler adapter. It does not execute the standalone preflight, pool composition, cached dependency readiness, or signal-driven drain contract. It is therefore not an admitted closed-beta production entry point until an independently verified platform-specific lifecycle provides equivalent guarantees.

Expired App Attest challenges, sessions, rate windows, and provider leases, and installation records (registered keys and receipts) unused for 12 months, can be pruned by an operator after durable configuration is injected:

```sh
npm run ops:prune-app-attest
```

The command reports fixed aggregate counts only. The 12-month installation retention is the period the public privacy policy promises (`APP_ATTEST_INSTALLATION_RETENTION`); change both together. An app whose record was deleted registers again on its next route request.

In production the database runs the same statements itself every night with pg_cron, as the table owner, so no pruning credential is needed anywhere else. The job is generated from `APP_ATTEST_RETENTION_STATEMENTS`:

```sh
npm run ops:app-attest-retention-sql   # rewrites docs/operations/app-attest-retention/SCHEDULE_V1.sql
```

A test fails if the committed SQL and the statements drift apart. Apply the file once to the production database; re-applying replaces the job.

## Example Request

```sh
curl -sS http://localhost:3000/api/parse-intent \
  -H "Content-Type: application/json" \
  -d '{
    "prompt": "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
    "locale": "de",
    "userLocationHint": null
  }'
```

Example shape:

```json
{
  "activityType": "hiking",
  "routeType": "loop",
  "startLocationQuery": "Schierke",
  "endLocationQuery": null,
  "regionQuery": null,
  "targetDistanceKm": 15,
  "targetDurationMinutes": null,
  "difficulty": "easy",
  "desiredFeatures": [],
  "avoidFeatures": ["repeatedPath"],
  "mustHaveExperiences": [],
  "preferredExperiences": [],
  "maxElevationGainMeters": null,
  "transportMode": "walking",
  "rawPrompt": "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
  "parserSource": "remoteAI",
  "confidence": 0.78
}
```

`mustHaveExperiences` and `preferredExperiences` accept `viewpoint`, `waterfall`, `peak`, `lake`, and `alpineHut`. They are requested experiences, not verified facts. A must-have is kept only when the prompt states a requirement ("unbedingt", "must"); otherwise it is returned as a preference. `maxElevationGainMeters` is returned only when the prompt contains that number.

The iOS app should still validate this intent before geocoding and routing. Real route geometry remains the job of GraphHopper or another routing engine.
