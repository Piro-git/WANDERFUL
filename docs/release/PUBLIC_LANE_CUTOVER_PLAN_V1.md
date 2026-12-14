# Public backend lane — cut-over plan for V1 (draft 2026-11-30)

Read-only plan by a review agent (Claude Sonnet) against `origin/main` `379fbe2`. Nothing in Vercel or Supabase was changed and no env values were read. Re-check env names with `vercel env ls production` before acting: the tool output hid 35 of 85 names.

## Findings that shape the plan

1. **Both lanes cannot run on one URL.** `backend/api/index.js` (`createVercelEntrypoint`) sends every request to the personal handler while `PERSONAL_TEST_ENABLED=true` and never falls through to App Attest. Switching it off also ends the owner's personal-phone lane at `backend-zeta-amber-69.vercel.app`.
2. **Env changes only apply on the next deployment, and every merge to `main` deploys.** The flip needs a merge freeze and a deliberate redeploy.
3. **The public lane is capped in code at about 10 research plans per day for all users together.** `dynamicResearchBudget.js` (`MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS = 10`, cost 12 per plan) and `validateDynamicResearchConfiguration` (every cost key ≤ 120, concurrency ≤ 2; intents cost 3, so ≤ 40 per day). Launch needs a code change and an owner decision on the daily ceiling.
4. **Only `APP_ATTEST_DATABASE_URL` is required for the V1 AI lane.** The research DB URLs are needed only with `OUTDOOR_RESEARCH_PLANNING_ENABLED=true`, which the V1 profile (`backend/container/dynamic-research-rollout-v1.json`) keeps false. `/api/llm-plan-route` does not use the research pool. `LAUNCH_V1_SCOPE_2026-11.md` should be corrected.

## Requirements in `productionConfiguration.js`

| Requirement | Status |
| --- | --- |
| `NODE_ENV=production` | name present |
| `TRAILMIND_RELEASE_STAGE` | name present; target must be `public` (`closed_beta` forbids `INTENT_PROVIDER_ENABLED`) |
| Insecure/mock flags exactly `"false"` | `INTENT_ALLOW_INSECURE_LOCAL_PARSING` and `INTENT_ALLOW_DETERMINISTIC_MOCK` not visible; must be present and `"false"` |
| `APP_ATTEST_DATABASE_URL` | not visible; use the Supabase session-mode pooler on port 5432 (Vercel is IPv4); URL may carry only `sslmode=verify-full` and `sslrootcert=/tmp/wanderful-app-attest-ca.pem`; CA env names present |
| App Attest verifier | `APP_ATTEST_APP_ID_PREFIX` needs the paid Apple Team ID; `APP_ATTEST_BUNDLE_ID=com.trailmind.app`; `APP_ATTEST_ENVIRONMENT=production`; validation categories to confirm on a real attestation; `APP_ATTEST_ALLOWED_BUNDLE_VERSIONS` must list every shipped build number |
| DB roles | `APP_ATTEST_RUNTIME_ROLE`, `APP_ATTEST_OPERATOR_ROLE` not visible; three distinct role names; runtime role must pass the exact-privilege admission SQL |
| Providers | GraphHopper and Google keys present; GraphHopper commercial plan and Gemini paid tier needed |
| Dynamic profile | `TRAILMIND_RUNTIME_PROFILE=dynamic-research-v1` and the five `*_ENABLED=true` flags; `DYNAMIC_RESEARCH_USER_AGENT` (with an https URL), `DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID`, `DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT` not visible |
| Cost windows | several present; `APP_ATTEST_INSTALLATION_WINDOW_SECONDS`, `APP_ATTEST_INTENT_INSTALLATION_MAX_COST`, `APP_ATTEST_INTENT_INSTALLATION_WINDOW_SECONDS` not visible; all windows exactly `86400` |
| `PERSONAL_TEST_ENABLED` | set `false` at the flip; keep `PERSONAL_TEST_TOKEN` until stable for rollback |
| Leftovers | `OWNER_ACCESS_*`, `PREPARATION_AI_ENABLED`, `ROUTE_WEATHER_ENABLED`, `APPLE_ACCOUNT_ENABLED`: keep or remove before going public; `OWNER_ACCESS_CAMPAIGN_ENABLED=true` would 404 all public traffic |

**Database (live Supabase "TrailMind Outdoor Staging V1").** Migrations 001–007, 009, 010 applied; **011 missing** (required by the `supabase-postgis-isolation-v2` policy; apply through the staging-v1 operator path in `docs/operations/staging-v1/database` with owner approval). `app_security_runtime_role` exists (login, NOINHERIT), PostgreSQL 17.6 with SSL, App Attest tables with RLS, retention cron installed. The project is on the free plan and auto-pauses; a pause fails closed (503). `docs/operations/durable-research-v1/STATUS.json` says the runtime role's full admission was never proven live.

## App-side changes (after the backend is verified live)

1. Public host pinned in the binary: prefer a custom domain such as `api.getwanderful.app`.
2. `Configuration/ResearchDeployment.json` → `production: { baseURL, verificationReceipt }`, then `node backend/scripts/configure-research-app.js` (regenerates `ResearchDeployment.xcconfig` with `PRODUCTION_BACKEND_BASE_URL`, `PRODUCTION_RESEARCH_ENABLED = true`, and `ResearchDeploymentIdentity.swift`; `Production.xcconfig` then enables `RESEARCH_GUIDED_PLANNING_ENABLED` and `REMOTE_INTENT_ENABLED`).
3. Superwall: `SUPERWALL_ENABLED = true` in `Production.xcconfig` and the `pk_` key in `PRODUCTION_SUPERWALL_PUBLIC_SDK_KEY`; keep `MONETIZATION_ENABLED` false.
4. `scripts/release-contract.json`: flags and `INTENT_BACKEND_BASE_URL`, `SUPERWALL_API_KEY`.
5. `scripts/verify-release-artifact.sh` (~l.157–175) assumes all flags false and all service values empty — replace with an explicit allowlist; update `scripts/test-release-artifact-verifier.sh`.
6. Tests: an `AppEnvironmentTests` case for the production lane; rerun `ReleaseSurfaceTruthTests`, `PrivacyReleaseContentTests`, `DurableResearchTransportTests`, `OutdoorAdventurePlanning*Tests`.
7. Docs: `docs/release/RELEASE_CONFIGURATION.md`, `LAUNCH_V1_SCOPE_2026-11.md`, privacy policy and App Privacy.

## Cut-over sequence

**Free, now:** (A) backend PR raising the research caps (after the owner sets the ceiling) with tests; (B) local dry-run of `evaluateProductionConfiguration` with fake values; (C) read-only admission SQL for `app_security_runtime_role`; (D) rehearse migration 011 on local Postgres 17 and run `test/postgresAppAttestIntegration.test.js`; (E) draft app PR with host, flags, contract, verifier and tests, not merged; (F) owner decisions below.

**Needs purchases:** Apple Developer (Team ID, App Attest, TestFlight), GraphHopper commercial plan, Gemini paid tier, Vercel Pro, Supabase Pro.

1. Staging deployment in a second Vercel project pointed at by the existing Staging app lane (`com.trailmind.app.staging`); check `/healthz` and `/readyz`; rollback = delete the project.
2. Apply 011 and any role/grant repair through the operator path; re-run admission SQL.
3. Merge freeze; set the missing public env vars, `PERSONAL_TEST_ENABLED` last.
4. Flip: `TRAILMIND_RELEASE_STAGE=public`, `PERSONAL_TEST_ENABLED=false`, redeploy; check `/healthz`, `/readyz`, region `fra1`; rollback = Vercel rollback to the previous production deployment.
5. One attested request from a TestFlight build (registration, session, one intent, one plan); check rows, windows and logs (no prompts or coordinates).
6. Commit the verification receipt, merge the app PR, archive, run the artifact verifier; confirm production READY and `/healthz`.

## Cost and limits

| Setting | Code default | Public lane |
| --- | --- | --- |
| Route global max cost | 5000 per 60 s | max 120 per 86400 s |
| Per-installation route cost | 60 per 300 s | max 120 per 86400 s |
| Intent global max cost | 1000 per 60 s | max 120 (≈ 40 intents per day) |
| Concurrency (route, intent) | 20, 10 | max 2 each |
| `DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT` | — | 1–10, 12 units per plan |

Units are not euros. Euro limits need a Google Cloud budget alert, the GraphHopper plan quota and Vercel spend management; nothing in the repo alerts.

## Open owner questions

1. Daily ceiling, and the real euro cost of one plan (Gemini + GraphHopper).
2. Public host/domain (pinned in the app for good).
3. A second Vercel project for staging (departs from "only `main` deploys").
4. Testing on the owner's phone after the flip (personal lane ends; TestFlight needs the paid account).
5. Vercel Hobby is non-commercial → Pro before launch; Supabase free plan pauses → paid plan.
6. Live latency and functional acceptance still open (go/no-go rerun).
7. OSM places refresh fails with HTTP 403 `invalid_load_token`; check Geoapify and Nominatim commercial terms.
8. Gemini paid tier for EEA/UK/CH; privacy retention text.
9. `APP_ATTEST_ALLOWED_BUNDLE_VERSIONS` must be updated for every uploaded build.
10. Keep or remove `OWNER_ACCESS_*` and `PREPARATION_AI_ENABLED` before going public.
