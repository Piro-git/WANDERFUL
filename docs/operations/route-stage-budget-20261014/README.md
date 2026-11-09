# One stage-budget acceptance job — proposed action

Root accepted product fix `a479deb56ed23ec04b78e425652d48c9bbd6b8c6` / backend tree `303f71e0cc79c42030fa1bf84cae5d1db41933d4`. This separate package prepares one new `stage_budget` job. It still needs Root's exact action review and new human approval. The previous selection approval was consumed. Preparation performs local tests and read-only external preflight only.

## Allocation and evidence

The exact dispatch flag is `approved_stage_budget_once`. The worker shares a request-local stage budget with the planner and reserves every paid transport attempt durably before HTTP. Limits are **11 Google / 3 GraphHopper**, at most four selection generations and one route correction. Stage caps are upper bounds within that shared total, not additive entitlements.

| Google stage | Cap |
| --- | ---: |
| Remote intent | 1 |
| Initial grounded search/read | 2 |
| Selection, including named resolutions and route correction | 4 |
| CurrentInformation search/read/extract | 3 |
| Quality, including corrected route | 2 |
| Shared total | **11** |

GraphHopper permits one geocode and at most two routes. Pending current information, final quality and useful route turns retain capacity; optional lookups are removed when they would consume this reserve. Required resolved places stay in every route; inaccessible required stops fail closed. No correction resets a stage or total counter. Local exhaustion is `research_budget_exhausted`, distinct from a real provider failure. The 100 m stop threshold and all geometry, backtracking and time limits stay unchanged.

The new exact phase and dispatch mode pass 33 composed scenarios against disposable PostgreSQL and synthetic HTTP. Two required names resolved sequentially, an optional stop failing at 112.0143 m and a fourth-turn correction complete with **11 Google / 3 GH**, four selection turns, three CurrentInformation generations, one quality review and three linked licensed Wikimedia photo HEAD checks. Batched named resolution takes 10/3. One named resolution plus a quality correction completes at 11/3 with two reviews. Two sequential names plus quality correction would need 12 Google: the 11-call budget deliberately refuses that path with `quality_revision_capacity`; no extra request is sent. Required-stop failure and true Google/GH 503 cases remain distinct.

The preceding real selection job used 6/2, all HTTP 200, and failed after a measured 112.01430079048102 m source-to-path miss. Its old fourth-turn cap blocked correction before HTTP. It never reached CurrentInformation, quality or Wikimedia. Plan time was 91316 ms, whole job 111261 ms. Original POI identity/path was not preserved. Synthetic success neither reconstructs that lost geometry nor predicts live latency. Complete live acceptance below 120000 ms remains open.

## Ledger

| Ledger | Actual now / previous ceiling | New ceiling |
| --- | ---: | ---: |
| Consumed backend acceptance | **38 Google / 13 GH** | History unchanged |
| New stage-budget job | Absent | **11 / 3** |
| Backend acceptance ceiling | 43 / 14 | **49 / 16** |
| Phone | 0/0 consumed, dormant | 12 / 3 unchanged |
| All acceptance ceiling | 55 / 17 | **61 / 19** |
| Historical non-acceptance | 12 / 0 | Unchanged |
| Historical plus acceptance ceiling | 67 / 17 | **73 / 19** |
| Original global wave | 16 / 10, requests 2 | Unchanged |
| Explicit additive ceiling | 51 / 7 | **57 / 9** |

Actual historical consumption is 50/13, including additive 34/3. Fully consuming this backend job gives historical 61/16 and additive 45/6. A later approved phone action could reach historical 73/19 and additive 57/9. The ceiling increase is 6 Google / 2 GH because the spent old job left 5/1 unused. Those unused slots are not permission: **the entire new 11/3 job needs fresh approval**. No phone borrowing or budget renewal.

## Exact action after review and human approval

1. Recheck source, clock, database and Vercel state read-only. Compare all eight old metadata rows, seven exact result-byte hashes, historical and old-eight-row digests, counters, security, zero active leases and unchanged grant. Any mismatch stops.
2. Apply the immutable hashed `routeStageBudgetSetup.sql` once to Supabase project `mbvzwsrtqcrwhvykugcd`. It extends the phase CHECK, adds a stage_budget 11/3/nine-minute CHECK and replaces the same two invoker guard functions. Existing tables, roles, privileges, policies, triggers and original wave guard stay unchanged. All old per-phase and cumulative bounds (12/4,19/4,22/5,30/8,37/11,43/14) remain attached to their old phases. New backend/all bounds are 49/16 and 61/19. Compare all eight old rows again.
3. Apply the separately hashed activation SQL once. It binds proposal fingerprint, backend source tree, request input, existing key/origin and fixed inherited grant. Database clock sets one millisecond-exact nine-minute expiry. Read it back with the frozen SQL; neither old results/counters nor phone are updated. The proposal fingerprint is not human approval evidence; preserve the actual human approval separately against this bundle.
4. Use the frozen backend-only stage and argv template once with Vercel project `prj_s58Xlu24J4AkuvUIjDaX5Uc454R7`, team `team_nvtnn3IzOLpftJqVS6hMkqCh`. It includes `--prod --skip-domain`, `vercel.route-acceptance.json` and `approved_stage_budget_once`. Only the exact read-back expiry is dynamic. Project rootDirectory must remain null, protection `all_except_custom_domains`, three public owner flags false and canonical deployment `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2`. No credential read/export or domain/configuration change.
5. Exclusively create `/private/tmp/route-stage-budget-deployment-dispatch.json` immediately before that one CLI invocation. Retain it on unknown outcome. Recover deployment identity and state read-only; never redispatch. Verify uploaded source SHA1/modes against the immutable manifest. Preserve exact stored result bytes/hash, private phase/geometry/quality/photo proof and final counters. Recheck old-eight/history digests. FAIL or unknown ends the action.

Phone stays dormant even after backend PASS until Root reviews the actual complete backend proof and a matching native endpoint/source/deployment. No native build/activation, canonical change, push or merge belongs to this package.

## Fixed grant and safeguards

Grant ends **2026-10-14T14:07:20.536Z**, 14 October at 16:07:20.536 Europe/Berlin. Never extend it. Activation's nine minutes include upload, queue and build. Activation, claim and first reservation require 270 seconds remaining, including existing worker abort 240 s and receipt reserve 30 s. Worker checks apply before pool creation and around first reservation. A committed reservation remains charged if the post-check fails. No paid attempt starts after expiry. Existing finalization within expiry +120 s is only for writing the receipt. Strict acceptance plan-plus-photo-check time stays below 120000 ms; backend/native 150/160 s timeouts stay unchanged.

Baseline guards: write `d2c5380355e39470ec52fd7e8f3cfe6a`, totals `16f77ffe5ac48a636cf90df646e28a8b`; original wave definition `d8b7ecca4776f5ae4346f9b16298da6d`. Latest result SHA256 `9387395023eab538730edaabf0585c1065c88f2ced047f9369fd3090dc225797`. Eight rows comprise seven finished FAIL jobs at 2/1,7/1,3/1,6/2,7/3,7/3,6/2 plus dormant phone. SQL checks all old hashes/grants. Source and approval reuse, history changes, replay, reset, concurrent overcharge and insufficient time are rejected.

Read-only DB preflight at 2026-10-13T22:32:31Z confirmed all eight saved rows and valid result bytes, backend38/13, historical12/0, global16/10/2, no lease and fixed grant. Old-eight digest `0d2bc5351a877fe50f9b2d53e34c5a13`; old-seven `69d9ded224edaf30a3539ad6f875fdf5`; history `e5bafdcf58649b3b7aa15a3fcf6586fd`. Vercel metadata at 22:33:22Z and DB security at 22:33:42Z matched protection, public flags, RLS, owners, all three invoker triggers and immutable-column/public-role protections. These are preparation evidence and must be refreshed immediately before any approved execution.

## Local validation

94 unit tests, 14 new-phase PostgreSQL tests containing 33 composed worker scenarios, and 14 prior-selection PostgreSQL regression tests pass without failure or skip. Node22, PostgreSQL17 and credential-cleared local environment. `src/ownerAccess/runRouteStageBudgetPostgresTests.js` and `runRouteSelectionPostgresTests.js` create/remove disposable localhost databases. The source/SQL/activation hashes, passing logs, tracked-file manifest, read-only snapshots and argv template are frozen in the separate private action bundle.
