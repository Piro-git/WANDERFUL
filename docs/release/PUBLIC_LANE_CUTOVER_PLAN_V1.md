# Switching the production backend to the App Store lane

Written 2 January 2027 against `codex/launch-backend` (base `codex/app-store-launch`, fbc00ab). It replaces the draft of 30 November 2026.

**Short version.** Nothing of this has been executed on Vercel, Supabase or DNS. The commands and SQL below were run on this Mac against a throwaway database and a stand-in for the Vercel program. Steps 1 to 6 change nothing for the owner's test phone. **Step 7 ends the personal test lane**, until someone rolls back. Plan about 45 minutes for steps 2 to 8 (an estimate), once the "before you start" list is complete.

## Before you start

All of these must be true. Each one is a stop.

- [ ] This branch's backend is merged into `main` and live. `main` does not know `/api/edit-route` yet, so the new app would get 404 when a route is adjusted.
- [ ] The edge address fix from "Code finding" is in that merge, or the owner accepts the workaround that is already in the settings below.
- [ ] The public privacy pages name the routing service that is switched on. Today they name GraphHopper only. The check in step 2 refuses openrouteservice until both pages name it.
- [ ] `docs/release/HIKING_PRODUCTION_V1.md` gives three map addresses, and they answer. Without them use the GraphHopper fallback under the settings block.
- [ ] The owner has: the "Sign in with Apple" key (`.p8` file and its 10 character key ID) and the openrouteservice key.
- [ ] Vercel Pro and Supabase Pro are bought. Vercel Hobby is for non-commercial use. A free Supabase project can pause, and then the public lane answers 503.
- [ ] No other merge to `main` until step 8 is done. **From step 5 on, every merge to `main` would trigger the switch.**

You need this repository at the merged `main`, Node 22 (`npm ci --ignore-scripts` in `backend/`), and a Vercel login (`npx vercel@69.7.0 whoami`). Run everything from the repository root, in one terminal window:

```sh
export LAUNCH_DIR="$HOME/wanderful-launch"
export VERCEL_SCOPE=team_nvtnn3IzOLpftJqVS6hMkqCh
vc() { npx --yes vercel@69.7.0 "$@" --scope "$VERCEL_SCOPE"; }
```

## Settings

### The complete list

This block is the single source: step 2 reads it from this file. Values in `<...>` are secrets or come from someone else.

```ini launch.env
NODE_ENV=production
TRAILMIND_RELEASE_STAGE=public
TRAILMIND_RUNTIME_PROFILE=dynamic-research-v1
TRAILMIND_APPLICATION_SCHEMA=trailmind_app
OWNER_ACCESS_CAMPAIGN_ENABLED=false
SHARED_OUTINGS_ENABLED=false
ROUTE_PROVIDER_ENABLED=true
INTENT_PROVIDER_ENABLED=true
PREPARATION_AI_ENABLED=true
LLM_FIRST_PLANNING_ENABLED=true
DYNAMIC_RESEARCH_ENABLED=true
DYNAMIC_WEB_RESEARCH_ENABLED=true
DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED=false
OUTDOOR_EVIDENCE_PROVIDER_ENABLED=false
OUTDOOR_RESEARCH_PLANNING_ENABLED=false
OUTDOOR_ROUTABLE_HIGHLIGHT_ACCESS_ENABLED=false
ROUTE_ALLOW_INSECURE_LOCAL_ROUTING=false
INTENT_ALLOW_INSECURE_LOCAL_PARSING=false
INTENT_ALLOW_DETERMINISTIC_MOCK=false
OUTDOOR_RESEARCH_PLANNING_ALLOW_INSECURE_LOCAL=false
APP_ATTEST_ALLOW_IN_MEMORY=false
AI_PROVIDER=google
GOOGLE_MODEL=gemini-3.8-flash
GOOGLE_API_KEY=<keep>
GRAPHHOPPER_API_KEY=<keep>
GEOAPIFY_API_KEY=<keep>
DYNAMIC_HIKING_PROVIDER=openrouteservice
OPENROUTESERVICE_API_KEY=<ORS_KEY>
DYNAMIC_HIKING_TERRAIN_ARCHIVE=<TERRAIN_URL>
DYNAMIC_HIKING_JUNCTIONS_ARCHIVE=<JUNCTIONS_URL>
DYNAMIC_HIKING_PLACES_ARCHIVE=<PLACES_URL>
DYNAMIC_RESEARCH_USER_AGENT=Wanderful/1.0 (https://getwanderful.app/support)
DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID=owner-launch-45-plans-per-day
DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT=45
PLAN_TALK_ANSWERS_PER_DAY=300
ROUTE_GLOBAL_MAX_COST=540
INTENT_GLOBAL_MAX_COST=540
APP_ATTEST_INSTALLATION_MAX_COST=120
APP_ATTEST_INTENT_INSTALLATION_MAX_COST=120
ROUTE_GLOBAL_WINDOW_SECONDS=86400
INTENT_GLOBAL_WINDOW_SECONDS=86400
APP_ATTEST_INSTALLATION_WINDOW_SECONDS=86400
APP_ATTEST_INTENT_INSTALLATION_WINDOW_SECONDS=86400
DYNAMIC_RESEARCH_CONCURRENCY_CEILING=4
ROUTE_GLOBAL_MAX_CONCURRENCY=4
INTENT_GLOBAL_MAX_CONCURRENCY=4
ROUTE_GLOBAL_LEASE_TTL_SECONDS=180
APP_ATTEST_APP_ID_PREFIX=8H37XAAK9S
APP_ATTEST_BUNDLE_ID=app.getwanderful.ios
APP_ATTEST_ENVIRONMENT=production
APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES=2,4
APP_ATTEST_ALLOWED_BUNDLE_VERSIONS=1.0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20
APP_ATTEST_CHALLENGE_EDGE_MAXIMUM=1000
APP_ATTEST_REGISTRATION_EDGE_MAXIMUM=1000
APP_ATTEST_ROUTE_SESSION_EDGE_MAXIMUM=1000
APP_ATTEST_ROUTE_SESSION_KEY_MAXIMUM=60
APP_ATTEST_DATABASE_URL=<new>
APP_ATTEST_DATABASE_CA_PEM=<certificate>
APP_ATTEST_DATABASE_CA_SHA256=807025ad50d4ed219d2c9c7d299c004f824eb00cf7f65afef607d07b72e6cafa
APP_ATTEST_DATABASE_POOL_MAX=4
APP_ATTEST_RUNTIME_ROLE=app_security_runtime_role
APP_ATTEST_CONTROL_ROLE=pruner_role
APP_ATTEST_OPERATOR_ROLE=migration_role
APPLE_ACCOUNT_ENABLED=true
APPLE_ACCOUNT_CLIENT_ID=app.getwanderful.ios
APPLE_ACCOUNT_CLIENT_IDS=app.getwanderful.ios
APPLE_ACCOUNT_TEAM_ID=8H37XAAK9S
APPLE_ACCOUNT_KEY_ID=<APPLE_KEY_ID>
APPLE_ACCOUNT_PRIVATE_KEY=<p8>
APPLE_ACCOUNT_DATABASE_URL=<keep>
APPLE_ACCOUNT_ENCRYPTION_KEY=<keep>
APPLE_ACCOUNT_SUBJECT_HASH_KEY=<keep>
APPLE_ACCOUNT_SESSION_HASH_KEY=<keep>
PERSONAL_TEST_ENABLED=false
```

GraphHopper fallback (map hosting or privacy text not ready): write `DYNAMIC_HIKING_PROVIDER=graphhopper` and delete the four lines below it. Hiking loops then lose the quality of the last phases.

### What that means for Vercel

Names were read from the live project on 2 January 2027. **Values were not read.** Most of them date from October 2026 test lanes, so every value above is written again, even where the name exists.

| State | Settings | Who supplies it |
| --- | --- | --- |
| **Already there, leave alone** (`<keep>`) | `GOOGLE_API_KEY`, `GRAPHHOPPER_API_KEY`, `GEOAPIFY_API_KEY`, `APPLE_ACCOUNT_DATABASE_URL`, `APPLE_ACCOUNT_ENCRYPTION_KEY`, `APPLE_ACCOUNT_SUBJECT_HASH_KEY`, `APPLE_ACCOUNT_SESSION_HASH_KEY`. Also the optional pair `OSM_PLACES_SUPABASE_URL` and `_KEY` | nobody, they are stored as secrets and cannot be read back |
| **Missing, secret** | `APP_ATTEST_DATABASE_URL` | step 2 creates a new password |
| | `APPLE_ACCOUNT_PRIVATE_KEY`, `APPLE_ACCOUNT_KEY_ID` | owner, Apple Developer → Keys |
| | `OPENROUTESERVICE_API_KEY` | owner, openrouteservice account |
| **Missing, not secret** | `PLAN_TALK_ANSWERS_PER_DAY`, `APP_ATTEST_APP_ID_PREFIX`, `DYNAMIC_HIKING_PROVIDER`, the three `DYNAMIC_HIKING_*_ARCHIVE`, `DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED`, `DYNAMIC_RESEARCH_CONCURRENCY_CEILING`, the three `APP_ATTEST_*_EDGE_MAXIMUM`, `APP_ATTEST_ROUTE_SESSION_KEY_MAXIMUM`, `OWNER_ACCESS_CAMPAIGN_ENABLED`, `SHARED_OUTINGS_ENABLED` | the block above, map addresses from `HIKING_PRODUCTION_V1.md` |
| **Exists, write again** | every other name in the block | the block above |
| **Remove before the switch** | `DYNAMIC_RESEARCH_MAX_GENERATIONS`, `DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS`. The personal lane ignores them, the public lane would be throttled by them | nobody |
| **Keep for rollback, remove when stable** | `PERSONAL_TEST_TOKEN`, all `OWNER_ACCESS_*`, `TRAILMIND_STAGING_PROJECT_REF_SHA256`, `ROUTE_WEATHER_ENABLED` | nobody |
| **Not used by this lane, remove later and separately** | the Supabase integration names `POSTGRES_*`, `SUPABASE_*`, `NEXT_PUBLIC_SUPABASE_*` | nobody |

Why some values look odd:

- **45 plans a day are 540 units for everybody together** (owner decision, 2 January 2027). A plan costs 12 units. Adjusting a route costs 2 to 6, a packing suggestion 1, checking conditions again 12, all from the same 540. So fewer than 45 plans are possible on a day with many changes. One phone may use 120 units. A window starts with its first request and lasts 24 hours, it does not reset at midnight.
- **Map addresses** have the form given in `HIKING_PRODUCTION_V1.md`, step 5 of its setup: junctions and terrain end in `junctions/regions.json`, places in `junctions/`.
- **The Buddy chat has its own limit:** `PLAN_TALK_ANSWERS_PER_DAY` is the number of answers a day for everybody, 60 at most for one phone. Unset or 0 switches the chat off and leaves planning on. 300 is a proposal, not yet confirmed by the owner: at about 0.6 US cents each it costs 2 US dollars a day at most. A running answer still takes one of the 4 places in `ROUTE_GLOBAL_MAX_CONCURRENCY`.
- **Concurrency 4**: the code default of 2 turns away a third person who plans at the same moment.
- **Edge limits 1000 and device limit 60**: see "Code finding". The defaults would stop all users together after 15 sessions in ten minutes, and one phone after 5. Each plan from text opens two sessions.

## App Attest: does it work for TestFlight and the App Store?

**Yes by configuration, not yet proven with a real phone.** No build has ever registered: `app_attest_keys` is empty.

- Apple gives TestFlight builds validation category 2 and App Store builds category 4. Both are listed. Both always use Apple's production App Attest environment.
- A build installed from Xcode has category 3 and will be refused. **After the switch a phone can only test through TestFlight.**
- Every build that should work must be listed, because the server checks the version at registration and again at every session. Apple's pages do not say whether this "bundle version" is the build number or the marketing version. So the list contains **`1.0` and the build numbers 1 to 20**. The first TestFlight phone answers the question (step 8).
- Never remove a number while that build is still installed somewhere. Version 1.1 or build 21 need a new value and a redeploy **before** the upload.

Sources: Apple's pages "Validating apps that connect to your server", "Attestation Object Validation Guide" and the App Attest environment entitlement, read on 2 January 2027.

## Steps

### 1. Merge the backend to `main` (personal lane keeps running)

Merge as AGENTS.md describes, with its checks. The personal test lane stays on, now with the new backend. Vercel needs its usual build time.

Check: `curl -s https://backend-zeta-amber-69.vercel.app/healthz` answers `{"status":"live"}`, and one plan and one route change work on the owner's phone.
Rollback: Vercel → project `backend` → Deployments → Instant Rollback.

### 2. Prepare the values on this Mac (nothing live)

Fill in the six values, then run the block. It reads the settings above and writes two private files: `launch.env` and `password.sql`. The password itself is only in `launch.env`. Nothing is shown.

```sh prepare
export P8_FILE="$HOME/Downloads/AuthKey_XXXXXXXXXX.p8" APPLE_KEY_ID=XXXXXXXXXX
export TERRAIN_URL= JUNCTIONS_URL= PLACES_URL=
printf 'openrouteservice key: '; read -rs ORS_KEY; export ORS_KEY; echo
```

```sh prepare-run
mkdir -p "$LAUNCH_DIR" && chmod 700 "$LAUNCH_DIR"
node --input-type=module <<'EOF'
import { readFileSync, writeFileSync } from "node:fs";
import { createHash, createHmac, pbkdf2Sync, randomBytes } from "node:crypto";
const dir = process.env.LAUNCH_DIR;
const plan = readFileSync("docs/release/PUBLIC_LANE_CUTOVER_PLAN_V1.md", "utf8");
const block = /```ini launch\.env\n([\s\S]*?)```/.exec(plan)[1];
const databaseUrl = (role, password) => `postgresql://${role}.mbvzwsrtqcrwhvykugcd:${password}` +
  "@aws-0-eu-central-1.pooler.supabase.com:5432/postgres?sslmode=verify-full&sslrootcert=%2Ftmp%2Fwanderful-app-attest-ca.pem";
const password = randomBytes(32).toString("base64url");
const standIn = name => name === "APPLE_ACCOUNT_DATABASE_URL"
  ? databaseUrl("wanderful_account_runtime", "kept-in-vercel") : randomBytes(32).toString("base64url");
const quoted = text => `"${text.trim().replace(/\r?\n/g, "\\n")}"`;
const env = block.trim().split("\n").map(line => {
  const [, name, value] = /^([A-Z0-9_]+)=(.*)$/.exec(line);
  const from = /^<(.+)>$/.exec(value)?.[1];
  if (!from) return line;
  if (from === "keep") return `${name}=${standIn(name)}`;
  if (from === "new") return `${name}=${databaseUrl("app_security_runtime_role", password)}`;
  if (from === "certificate") return `${name}=${quoted(readFileSync("backend/test/fixtures/supabase-public-ca-20261005.pem", "utf8"))}`;
  if (from === "p8") return `${name}=${quoted(readFileSync(process.env.P8_FILE, "utf8"))}`;
  if (!process.env[from]) throw new Error(`${from} is empty`);
  return `${name}=${process.env[from]}`;
});
const salt = randomBytes(16), rounds = 4096;
const salted = pbkdf2Sync(password, salt, rounds, 32, "sha256");
const mac = text => createHmac("sha256", salted).update(text).digest();
const stored = createHash("sha256").update(mac("Client Key")).digest("base64");
const verifier = `SCRAM-SHA-256$${rounds}:${salt.toString("base64")}$${stored}:${mac("Server Key").toString("base64")}`;
writeFileSync(`${dir}/launch.env`, env.join("\n") + "\n", { mode: 0o600 });
writeFileSync(`${dir}/password.sql`, `ALTER ROLE app_security_runtime_role PASSWORD '${verifier}';\n`, { mode: 0o600 });
console.log(`${env.length} settings written`);
EOF
node backend/scripts/check-public-lane-config.js --submission "$LAUNCH_DIR/launch.env"
```

Check: the last line is `RESULT ready`. Every line with `FAIL` names what is wrong. Do not go on with a `FAIL`.
For the seven kept secrets the file holds stand-ins, so the check says nothing about their real values.
Rollback: `rm -r "$LAUNCH_DIR"`.

### 3. Database: migration 011 and the password (no effect on the personal lane)

The personal lane does not use this database for its sign-in. Migration 011 changes a setting of eight helper functions, no data and no rights. The public lane would also start without it.

The reviewed launcher `node scripts/staging/phase1-v2-operator.js` still stops with `observer_required`. So run this in the Supabase SQL editor of project `mbvzwsrtqcrwhvykugcd`, as `postgres`:

```sql 011-apply
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL ROLE migration_role;
SET LOCAL ROLE trailmind_app_owner;
SET LOCAL search_path = trailmind_app, pg_catalog, trailmind_gis, pg_temp;
ALTER FUNCTION trailmind_app.outdoor_research_reject_audit_mutation() SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_validate_assertion_write() SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_validate_relationship_source_class() SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_validate_derived_feature_write() SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_validate_policy_timestamps() SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_deterministic_uuid_v3(text, text) SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_validate_projection_assertion() SET search_path = pg_catalog, trailmind_app;
ALTER FUNCTION trailmind_app.outdoor_research_validate_projection_relationship() SET search_path = pg_catalog, trailmind_app;
INSERT INTO trailmind_app.trailmind_schema_migrations (version)
  VALUES ('011_pin_security_invoker_function_search_paths.sql');
COMMIT;
```

Check, in a new query. It must answer `8`, `10` and `011_pin_security_invoker_function_search_paths.sql`:

```sql 011-check
SELECT
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'trailmind_app' AND p.proname LIKE 'outdoor\_research\_%'
      AND p.proconfig = ARRAY['search_path=pg_catalog, trailmind_app']) AS pinned,
  (SELECT count(*) FROM trailmind_app.trailmind_schema_migrations) AS ledger_rows,
  (SELECT max(version) FROM trailmind_app.trailmind_schema_migrations) AS latest;
```

Rollback, only if something else breaks because of it:

```sql 011-rollback
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL ROLE migration_role;
SET LOCAL ROLE trailmind_app_owner;
ALTER FUNCTION trailmind_app.outdoor_research_reject_audit_mutation() RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_validate_assertion_write() RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_validate_relationship_source_class() RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_validate_derived_feature_write() RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_validate_policy_timestamps() RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_deterministic_uuid_v3(text, text) RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_validate_projection_assertion() RESET search_path;
ALTER FUNCTION trailmind_app.outdoor_research_validate_projection_relationship() RESET search_path;
DELETE FROM trailmind_app.trailmind_schema_migrations
  WHERE version = '011_pin_security_invoker_function_search_paths.sql';
COMMIT;
```

Then run the one line of `password.sql` the same way (`pbcopy < "$LAUNCH_DIR/password.sql"`). It contains a one-way check value, not the password. No deployed setting uses this role today, because Vercel has no `APP_ATTEST_DATABASE_URL`.
Rollback: `ALTER ROLE app_security_runtime_role PASSWORD NULL;`

### 4. Ask the real database from this Mac (reads only)

This starts the public entrypoint locally with the new settings and asks if it is ready. It proves the password, the verified connection and the exact rights of the role **before** anybody is interrupted.

```sh preflight
node --input-type=module <<'EOF'
import { readFileSync, rmSync } from "node:fs";
import { createVercelHandler } from "./backend/api/index.js";
import { parseEnvFile } from "./backend/scripts/check-public-lane-config.js";
const env = parseEnvFile(readFileSync(`${process.env.LAUNCH_DIR}/launch.env`, "utf8"));
const handler = createVercelHandler({ env });
let status;
await handler({ method: "GET", url: "/readyz", headers: {} }, { writeHead(code) { status = code; }, end(body) { console.log(status, body); } });
rmSync("/tmp/wanderful-app-attest-ca.pem", { force: true });
process.exit(status === 200 ? 0 : 1);
EOF
```

Check: `200 {"status":"ready"}`. With `503` stop here. The usual reasons are a paused Supabase project, a password that was not set, or a database address your network blocks.
Rollback: nothing was changed.

### 5. Put the settings into Vercel (no effect until the next deployment)

Dashboard first: project `backend` → Deployments. Copy the address of the current production deployment. It is the rollback target of step 7:
`export BEFORE=backend-….vercel.app`. **No merge to `main` from here on.**

```sh upload
vc env rm DYNAMIC_RESEARCH_MAX_GENERATIONS --environment production --project backend --confirm-name DYNAMIC_RESEARCH_MAX_GENERATIONS
vc env rm DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS --environment production --project backend --confirm-name DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS
node --input-type=module <<'EOF'
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { parseEnvFile } from "./backend/scripts/check-public-lane-config.js";
const plan = readFileSync("docs/release/PUBLIC_LANE_CUTOVER_PLAN_V1.md", "utf8");
const block = /```ini launch\.env\n([\s\S]*?)```/.exec(plan)[1];
const values = parseEnvFile(readFileSync(`${process.env.LAUNCH_DIR}/launch.env`, "utf8"));
const secret = /_KEY$|_PEM$|_SHA256$|DATABASE_URL$|^PERSONAL_TEST_ENABLED$/;
let written = 0;
for (const [, name, template] of block.matchAll(/^([A-Z0-9_]+)=(.*)$/gm)) {
  if (template === "<keep>") continue;
  const result = spawnSync("npx", ["--yes", "vercel@69.7.0", "env", "add", name, "--environment", "production", "--project", "backend",
    "--force", "--yes", secret.test(name) ? "--sensitive" : "--no-sensitive", "--scope", process.env.VERCEL_SCOPE],
    { input: values[name], stdio: ["pipe", "ignore", "ignore"] });
  if (result.status !== 0) { console.log(`STOPPED at ${name}`); process.exit(1); }
  written += 1;
}
console.log(`${written} settings stored, PERSONAL_TEST_ENABLED last`);
EOF
vc env ls production --project backend
```

Check: no `STOPPED`, and the list shows every name of the block as just changed. If it stopped, run the block again, it overwrites. (The two `env rm` lines then report that the name is gone.)
Rollback: the running deployment keeps its old values. To leave everything as it was for later merges, set `PERSONAL_TEST_ENABLED` back to `true` (rollback B in step 7, without the redeploy).

### 6. Attach the public address (personal lane keeps running)

The DNS of `api.getwanderful.app` already points to Vercel. Only the link to the project is missing.

```sh
vc domains add api.getwanderful.app backend
curl -s https://api.getwanderful.app/healthz
```

Check: `{"status":"live"}` with a valid certificate. This can take a few minutes. Until step 7 this address answers with the personal lane, which refuses everybody without the owner's token.
Rollback: project `backend` → Settings → Domains → remove `api.getwanderful.app`. Leave the DNS alone.

### 7. The switch (**the personal test lane stops here**)

```sh
vc redeploy "$BEFORE" --environment production
```

The personal lane answers until the new deployment is ready, then it is off on both addresses, without an end date. The owner's Xcode test build cannot plan any more.

Check, in this order:

| Request | Expected |
| --- | --- |
| `curl -s https://api.getwanderful.app/healthz` | `{"status":"live"}` |
| `curl -s https://api.getwanderful.app/readyz` | `{"status":"ready"}` |
| `for p in parse-intent llm-plan-route edit-route plan-talk preparation; do curl -s -o /dev/null -w "$p %{http_code}\n" -X POST -H 'content-type: application/json' -d '{}' https://api.getwanderful.app/api/$p; done` | `parse-intent 401`, the other four `400`. `404` means the route is missing, `503` that the lane is not ready |
| `curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'content-type: application/json' -d '{"purpose":"registration"}' https://api.getwanderful.app/api/app-attest/challenge` | `200` |
| `curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'content-type: application/json' -d '{}' https://api.getwanderful.app/api/account/apple/sign-in` | `400`. `503` means the account settings are wrong, `404` that accounts are off |

`healthz` alone proves nothing, it also answers when the lane is broken. `readyz` is the real check.

**Rollback A, seconds:** `vc rollback "$BEFORE"`. The old deployment keeps its old settings, so the personal lane is back. On Hobby this works only for the deployment directly before. After a rollback, merges to `main` no longer go live until someone promotes a deployment (`vc promote <address>`).

**Rollback B, one build, always works:**

```sh
printf true | vc env add PERSONAL_TEST_ENABLED --environment production --project backend --force --yes --sensitive
vc redeploy "$BEFORE" --environment production
```

Use A first. If you stay rolled back, also store the value from B, or the next deployment switches again.

### 8. First real phone, then finish

1. App side, separate change: in `Configuration/ResearchDeployment.json` set `"production": {"baseURL": "https://api.getwanderful.app/", "verificationReceipt": "docs/release/<receipt of step 7>"}`, run `node backend/scripts/configure-research-app.js`, then the same with `--check`. Without it the release app has no backend address.
2. Upload the build to TestFlight and install it. Plan one route, change it once, sign in with Apple and delete the account again.
3. Look at what Apple sent, in the SQL editor:

```sql first-phone
SELECT bundle_version, validation_category, environment, count(*) FROM trailmind_app.app_attest_keys GROUP BY 1, 2, 3;
```

Expected: category `2` and a version from the list. If the phone is refused and this table is empty, the version or the category did not match. Use rollback A if the owner needs the personal lane meanwhile.

4. `rm -r "$LAUNCH_DIR"`. Merges to `main` are free again.
5. After a stable week remove the names listed as "remove when stable". From then on rollback B needs a new token.

## Who is interrupted, and for how long

| Step | Personal test lane |
| --- | --- |
| 1 | swapped to the new backend, no outage expected |
| 2 to 6 | none |
| 7 | **off from the moment the deployment is ready until a rollback** |
| 8 | stays off. Testing continues with TestFlight, or with the test server on the Mac |

Both lanes cannot run in one deployment: `backend/api/index.js` sends every planning request to the personal lane while `PERSONAL_TEST_ENABLED=true`. So do step 7 only when the TestFlight build is about to be uploaded.

## Does the new app find all its routes?

Yes, with this branch's backend. Read in `backend/src/server.js`, `backend/api/index.js` and `backend/src/appAttest/routeSessionAuthorizer.js`, and called on the local rehearsal.

| App call | Public lane | Protection |
| --- | --- | --- |
| `/api/app-attest/challenge`, `register`, `route-session` | yes | App Attest |
| `/api/parse-intent` | yes | session, scope intent, 3 units |
| `/api/llm-plan-route`, including stays and day ends | yes | session, 12 units |
| `/api/edit-route` | yes, **but missing on `main` today** | the same session, 2, 4 or 6 units |
| `/api/plan-talk` | yes, **but missing on `main` today** | the same session, own daily limit |
| `/api/preparation` | yes | the same session, 1 unit |
| `/api/account/*` | yes, own lane and own database role | Apple token or account session |
| `/api/account/outings/*` | off, as the app's release settings are | `SHARED_OUTINGS_ENABLED=false` |

Weather comes from Apple on the phone, not from this backend.

## Code finding: all users share one address limit

`backend/api/index.js` (object passed to `createIntentRequestHandler`, lines 51 to 60) gave no `edgeIdentityResolver`. `backend/src/server.js` then used the address of the network connection. Behind Vercel that should be Vercel's own proxy, not the user (taken from Vercel's documentation, not measured live). With the code defaults everybody together gets 20 challenges in 5 minutes, 10 registrations in 10 minutes and 15 sessions in 10 minutes. In the rehearsal the 21st challenge was refused although each came with another `x-real-ip`.

**Fixed on 2 January 2027** on `codex/app-store-launch`: the entrypoint now passes `x-real-ip`, which Vercel sets itself. The account lane already limits that way (`backend/src/accounts/vercelAccountRuntime.js`). Keep the three limits at 1000 until two phones in different networks have been seen to count separately in step 8, then lower them to 300.

## Decisions for the owner

1. **Daily budget.** Decided on 2 January 2027: 45 for TestFlight and review. Raise it before the public release, once the cost per plan and per chat is known. The number is fixed in the checker on purpose (`LAUNCH_PLANS_PER_DAY`).
2. **Day of the switch.** Recommendation: the day the first TestFlight build is uploaded, not earlier.
3. **Routing service.** openrouteservice needs the changed privacy pages and the hosted maps. Recommendation: wait for both instead of launching with the fallback.
4. **Purchases** before the switch: Vercel Pro and Supabase Pro.

## What was checked, and what was not

**Measured on 2 January 2027, on this Mac** (PostgreSQL 17 with Supabase-like roles, started for this and deleted afterwards; SQL and commands taken straight from this file):

- Migration 011: applied, rolled back to today's live state, applied again. Function bodies, owners and rights stayed the same. The reviewed runner then found nothing left to do. Running it twice by mistake is refused and changes nothing.
- Step 2 wrote 73 settings (`PLAN_TALK_ANSWERS_PER_DAY` came later and makes 74). The check passes except for the routing service, as long as the privacy pages do not name openrouteservice. With the GraphHopper fallback it passes completely. Removing any single setting is refused by name.
- Step 4: `503` without the password, `200` with it, `503` after its rollback. Here the local database stood in for Supabase, so the real address and its certificate were not tested.
- Step 5 against a stand-in for the Vercel program: 66 settings (now 67), `PERSONAL_TEST_ENABLED` last, no empty value.
- Step 7: the answers in the table come from the real entrypoint with the settings above. With rollback B the personal lane answers again.

**Read live, nothing changed:** names of the Vercel settings, DNS, deployments; database roles, rights and migration list.

**Not checked:**

- Any step on the real Vercel project, and the real login of `app_security_runtime_role` at Supabase.
- App Attest with a real phone, Sign in with Apple with the real key, a paid plan through the public lane.
- The address Vercel shows to the function. The effect of a shared address is measured, that Vercel shares it is taken from its documentation.
- Whether `vercel env add --force` may replace a setting that is stored as a secret. If it refuses, step 5 stops at that name. Then change the value in the dashboard.
