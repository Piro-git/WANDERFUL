# Task handoff

- Task / branch: public backend lane preparation / `codex/public-lane-prep` (draft PR, not merged)
- Status: ready for review (free, reversible preparation only)
- Last writer: local; active
- Goal: prepare the switch of the backend to the public App Store lane per `docs/release/PUBLIC_LANE_CUTOVER_PLAN_V1.md` (PR #74, branch `codex/public-lane-plan`). Nothing was deployed; no Vercel, Supabase or domain setting was touched; no migration was applied to any remote database; no secret value was read.

## Completed and decisions (2026-11-30)

Owner decisions: public host `api.getwanderful.app` (pinned in the app later, **not configured anywhere yet**); a separate free Vercel staging project is approved for later (**not created**); the daily plan ceiling is decided after a cost measurement, so it is configurable and no new number is hardcoded.

### A. Configurable public-lane ceilings

Before this change the public lane was capped in code for all users together: `MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS = 10`, every cost key at most 120 and concurrency at most 2 (about 10 plans and about 40 intent parses a day). Now the ceilings come from the environment, with explicit hard bounds, and every invalid, missing or out-of-bound value still fails closed (startup preflight blocked, admission `authorization_unavailable` 503).

| Env key | Required | Default / bound | Meaning |
| --- | --- | --- | --- |
| `DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT` | yes (no default) | integer 1 to **5000** (hard bound in code; was 1 to 10) | Research plans per day for all users; 12 cost units each. |
| `ROUTE_GLOBAL_MAX_COST` | yes | whole multiple of 12, 12 to limit x 12 | Global route cost per 86400 s window. |
| `APP_ATTEST_INSTALLATION_MAX_COST` | yes | whole multiple of 12, 12 to limit x 12, and at most 10000 (authorizer cap) | Per-installation route cost per day. |
| `INTENT_GLOBAL_MAX_COST` | yes | 1 to `max(120, limit x 12)` | Global intent cost per day; one parse costs 3 (`INTENT_REQUEST_COST`), so limit x 12 allows 4 parses per plan. |
| `APP_ATTEST_INTENT_INSTALLATION_MAX_COST` | yes | 1 to `max(120, limit x 12)` and at most 10000 | Per-installation intent cost per day. |
| `ROUTE_GLOBAL_MAX_CONCURRENCY`, `INTENT_GLOBAL_MAX_CONCURRENCY` | yes | 1 to the concurrency ceiling | Simultaneous admitted operations. |
| `DYNAMIC_RESEARCH_CONCURRENCY_CEILING` | no | unset = **2**; integer 1 to **20** (was fixed 2) | Highest value the two concurrency keys may take. |
| `*_WINDOW_SECONDS` (route global, installation, intent global, intent installation) | yes | exactly `86400` | Unchanged. |

Unchanged behaviour: with the production values valid today (limit at most 10, costs at most 120, concurrency at most 2) every accepted and rejected combination is identical, because the cost bound is `max(120, limit x 12)` and the concurrency default is 2. Personal-test and owner lanes build their own env (limit 10, cost 120) and are untouched. Units are request-cost units, not euros: euro limits still need provider budgets (Google Cloud budget alert, GraphHopper plan quota, Vercel spend management).

Env example for **200 plans per day** (per user 10 plans / 40 intents a day, 2 concurrent):

```
DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT=200
ROUTE_GLOBAL_MAX_COST=2400
APP_ATTEST_INSTALLATION_MAX_COST=120
INTENT_GLOBAL_MAX_COST=2400
APP_ATTEST_INTENT_INSTALLATION_MAX_COST=120
ROUTE_GLOBAL_MAX_CONCURRENCY=2
INTENT_GLOBAL_MAX_CONCURRENCY=2
```

Env example for **1000 plans per day** (4 concurrent):

```
DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT=1000
ROUTE_GLOBAL_MAX_COST=12000
APP_ATTEST_INSTALLATION_MAX_COST=120
INTENT_GLOBAL_MAX_COST=12000
APP_ATTEST_INTENT_INSTALLATION_MAX_COST=120
DYNAMIC_RESEARCH_CONCURRENCY_CEILING=4
ROUTE_GLOBAL_MAX_CONCURRENCY=4
INTENT_GLOBAL_MAX_CONCURRENCY=4
```

Both sets also need the four `*_WINDOW_SECONDS` keys at `86400` (already set in production). Changing values never resets durable counters; a new deployment is needed for env changes to apply.

Docs: the stale `DYNAMIC_RESEARCH_BUDGET_EXPIRES_AT` paragraph in `docs/operations/durable-research-v1/DEPLOYMENT.md` is replaced. That key is read only by the owner phone-test scripts (`dynamicResearchAllowance.js`); the production budget and authorizer never read it. `backend/docs/durable-dynamic-research-release.md`, `backend/container/dynamic-research-rollout-v1.json` and `backend/config.example.env` state the new bounds.

Code: `backend/src/operations/dynamicResearchBudget.js` (`MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS` 5000, `dynamicResearchCostCeiling`, `dynamicResearchConcurrencyCeiling`), `productionConfiguration.js` (`validateDynamicResearchConfiguration` uses them). `requireVerifiedDatabaseTLS` moved unchanged from `api/index.js` to `src/operations/vercelDatabaseCA.js` so the dry run reuses the production check.

### B. Offline dry run

`node backend/scripts/check-public-lane-config.js [file.env]` (default `backend/config/public-lane.example.env`, fake placeholders only). It builds the environment from the file alone (never `process.env`), contacts nothing, writes nothing, and prints one `PASS`/`FAIL`/`SKIP` line per check id plus a result; values and malformed lines are never printed. It runs `evaluateProductionConfiguration` (13 checks) plus public-lane checks: stage `public`, dynamic profile on, personal-test lane off, owner campaign not blocking, database URL verified-TLS shape (the exact production function), session-mode port 5432 and `/postgres`, three distinct non-privileged role names, URL user equals `APP_ATTEST_RUNTIME_ROLE`, CA material (SKIP unless `APP_ATTEST_DATABASE_CA_PEM`/`_SHA256` are in the file), and that the runtime pool and the exact-privilege admission probe can be built (stub pool, no network).

- Full fake set: 22 PASS, 1 SKIP (no CA material), `RESULT ready`, exit 0.
- `GRAPHHOPPER_API_KEY` removed: `FAIL production_configuration.provider_configuration`, `RESULT blocked (1 failed)`, exit 1.
- Role names in the example (`app_security_control_role`, `app_security_operator_role`) are placeholders; see C for the live roles.

### C. Database readiness (read-only SELECT/catalog queries on `mbvzwsrtqcrwhvykugcd`, PostgreSQL 17.6; nothing was changed)

Admission SQL for `APP_ATTEST_RUNTIME_ROLE` (`stagingDatabaseAdmissionProbe`) needs `current_user = session_user = role`, so the real probe can only run as that role with its password. I evaluated the same conditions from the catalog by role name instead:

| Condition | Live state |
| --- | --- |
| Role `app_security_runtime_role` | exists; login, NOINHERIT; not superuser/createdb/createrole/replication/bypassrls; no memberships; owns no objects or schemas |
| Role `search_path` | `pg_catalog, trailmind_app, pg_temp` (set on the role) |
| Schemas | USAGE only on `trailmind_app` (owner `trailmind_app_owner`); no USAGE/CREATE on `public`, `extensions`, `trailmind_gis`; no CREATE on any schema |
| Database | CONNECT only; no CREATE/TEMPORARY; owner `postgres` |
| Six App Attest tables | all in `trailmind_app`, owner `trailmind_app_owner`, RLS enabled, 1 to 4 policies each; no shadow table in `public` |
| Table privileges | exactly the manifest: challenges, keys, route_sessions, rate_windows, provider_leases = SELECT/INSERT/UPDATE; request_ids = INSERT; no DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN, no grant options, no column-level extras |
| Sequences, EXECUTE on app functions | none in `trailmind_app`/`public`; no EXECUTE on any `trailmind_app` function |
| PostGIS topology | extension owner `supabase_admin`, schema `trailmind_gis` owned by `postgres`, no function owner mismatch, no CREATE grant for non-owners |
| Retention | pg_cron job `wanderful-app-attest-retention` (`17 3 * * *`); `pruner_role` has DELETE on the four prunable tables |
| Rows | `app_attest_keys` empty |

Result: by catalog evaluation the runtime role satisfies every privilege condition I could evaluate without its credentials. Not provable here: the live admission itself (role login), the exact-privilege `has_any_column_privilege` ladder for every column, and `STATUS.json`'s note that full admission was never proven live stays true until someone connects as the role.

Open items: (1) **`APP_ATTEST_CONTROL_ROLE` and `APP_ATTEST_OPERATOR_ROLE` must name three distinct roles that all exist** (admission checks that all three names exist). Only `app_security_runtime_role` is named in the docs. By their grants, `pruner_role` (login, DELETE-only retention) is the natural control role and `migration_role` the natural operator role; this is my inference from the schema, to be confirmed by the database lane owner before setting the env. (2) `TRAILMIND_APPLICATION_SCHEMA=trailmind_app`.

**Migration 011 is missing**: ledger `trailmind_app.trailmind_schema_migrations` holds 001 to 007, 009, 010 (all applied 2026-08-30) and not 011. Effect: exactly the eight `trailmind_app.outdoor_research_*` trigger/helper functions (`reject_audit_mutation`, `validate_assertion_write`, `validate_relationship_source_class`, `validate_derived_feature_write`, `validate_policy_timestamps`, `deterministic_uuid_v3`, `validate_projection_assertion`, `validate_projection_relationship`) have no pinned `search_path` (all eight `proconfig` empty). 011 only sets `search_path = pg_catalog, trailmind_app` on them: no policy, grant or data change. It does not affect App Attest, the V1 AI lane or the runtime-role admission, but it is the Supabase security-advisor finding and part of the `supabase-postgis-isolation-v2` policy. `012_apple_accounts.sql` is outside that policy and not needed for V1. The migration ledger is a strict prefix check, so 011 is the only pending item.

Operator steps for 011 (do not run before the owner approves; the project is on the free plan and auto-pauses, so check it is `ACTIVE_HEALTHY` first):

1. Preconditions: owner approval; the intended commit contains `backend/migrations/011_pin_security_invoker_function_search_paths.sql` unchanged (SHA-256 is verified by the runner against the admitted copy); no concurrent Phase 1 operator session.
2. Sanctioned path (`docs/operations/staging-v1/database`): `cd backend && npm ci --ignore-scripts && npm run db:migrate:supabase-postgis-isolation-v2:preflight` (offline, synthetic observations), then the live launcher `node scripts/staging/phase1-v2-operator.js --ca-file <abs path> --endpoint session --address <exact ip>` with no-echo password intake. **Today the live launcher stops with `observer_required`**: no reviewed machine observer is installed (`SECURE_PHASE_1_V2_LIVE_LAUNCHER_V1.md`). The runner itself (`runMigrationPolicy`) would apply only the ledger remainder, which is 011, as `postgres` then `SET LOCAL ROLE migration_role`, then `trailmind_app_owner`, inside one transaction with the ledger insert.
3. Until an observer is reviewed, the equivalent manual fallback, with explicit owner approval, is one transaction as `postgres` (which is a member of both roles):
   `BEGIN; SET LOCAL ROLE migration_role; SET LOCAL ROLE trailmind_app_owner; SET LOCAL search_path = trailmind_app, pg_catalog, trailmind_gis, pg_temp;` then the eight `ALTER FUNCTION ... SET search_path = pg_catalog, trailmind_app;` statements of the file, then `INSERT INTO trailmind_app.trailmind_schema_migrations (version) VALUES ('011_pin_security_invoker_function_search_paths.sql');` then `COMMIT;`. The ledger insert is mandatory, otherwise the next runner run applies it again (harmless, repeatable) but the ledger would not match.
4. Verify read-only: all eight functions show `search_path=pg_catalog, trailmind_app` in `pg_proc.proconfig`; the ledger has 10 rows ending in 011; `get_advisors` security shows the eight `function_search_path_mutable` notices gone; re-run the catalog checks of C.
5. Rollback: `ALTER FUNCTION ... RESET search_path` for the eight functions and delete the ledger row; metadata only.

### D. Local rehearsal

PostgreSQL 17.10 (Homebrew, PostGIS available) was started as a throwaway cluster on 127.0.0.1:55437 and removed afterwards.
- `TRAILMIND_TEST_DATABASE_URL=... node --test test/postgresAppAttestIntegration.test.js`: 8 tests, 8 pass.
- Reduced 011 rehearsal on a scratch database with the live role layout: migrations 001 to 007 and 010 applied, then 011 twice as `trailmind_app_owner`: the eight functions went from empty `proconfig` to `search_path=pg_catalog, trailmind_app`; function bodies, owners, ACLs, policy count (0) and trigger count (15) unchanged; the second run was a no-op; `ALTER FUNCTION` also works through `SET ROLE migration_role` then `trailmind_app_owner`. 009 aborted on its own self-check because the scratch database lacks the managed-Supabase fixture (supautils), so this is **not** the full V2 proof (`npm run test:supabase-postgis-isolation-v2` needs `TRAILMIND_SUPAUTILS_LIBRARY_PATH`, not installed here) and was not run.

## Checks

Node v22.22.3, branch based on `origin/main` 379fbe2 (fetched before the work; no newer main commit was merged in):

- `cd backend && npm ci --ignore-scripts`: ok, 0 vulnerabilities.
- `npm run build` (`check-javascript.js`): 588 files checked, 0 failures.
- `npm test`: 2492 tests, 2474 pass, **0 fail**, 0 cancelled, 18 skipped (database-backed integration tests that need `TRAILMIND_TEST_DATABASE_URL` or the supautils fixture), 130 suites. New/changed tests: `test/dynamicResearchAllowance.test.js` (+2), `test/durableResearchIntegration.test.js` (+1), new `test/publicLaneConfigDryRun.test.js` (7).
- `node --test backend/quality-gates/routeAcceptance.test.js`: 10 pass, 0 fail.
- `node backend/scripts/configure-research-app.js --check`: passed (no credentials read).
- `test/postgresAppAttestIntegration.test.js` against local PostgreSQL 17.10: 8 pass (D).
- Not run: the full `npm run test:postgres-integration` set and `test:supabase-postgis-isolation-v2` (need more fixtures; supautils missing), iOS builds and tests (no iOS file touched), any live or Vercel check.

## Remaining and next action

1. Owner: choose the daily ceiling after the cost measurement, then set the keys above in the real production env together with the missing public-lane keys from the plan (`PERSONAL_TEST_ENABLED=false` last). Merging this PR does not change production behaviour while the env values stay as they are.
2. Confirm the control/operator role names (C) and the application schema; run `node backend/scripts/check-public-lane-config.js` locally against a real env file only on the owner's machine (values are never printed), never in CI.
3. Apply 011 with owner approval (C steps); decide between installing the reviewed observer and the manual fallback.
4. Later, with the owner's go: pin `api.getwanderful.app` in the app, create the free staging Vercel project, and the remaining plan items (E to F of the plan).

## Continuation

Fetch `codex/public-lane-prep`, preserve existing work, inspect its commit and read this file before editing. Related: PR #74 (plan).
