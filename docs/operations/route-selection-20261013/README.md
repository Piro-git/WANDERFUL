# One route-selection acceptance job — offline proposal

Product fix `f2df381687614a4e4c4a0ccb069549f4a8f7d22f` was independently accepted by Root. This package prepares one new `selection` phase after six spent backend jobs. Root must review its immutable private action bundle, then the human must approve this exact additional action. No SQL, deployment, provider call, domain change or phone activation is authorized by this document.

## Minimal allocation and complete composition

| Google purpose | Maximum |
| --- | ---: |
| Remote intent | 1 |
| Initial grounded search and read | 2 |
| Selection: important named-place resolution, first route, one correction | 3 |
| CurrentInformation search/read/extract | 3 |
| Quality, including the corrected route | 2 |
| Total | **11** |

GraphHopper allows one geocode plus two route calculations: **3**. The general category lookup is already performed before selection; it costs no model steering turn. Important source-named places remain resolvable. All Google HTTP attempts, including search/read/extraction, helper and retry attempts, share transactional reservations. The planner has ten generation reservations after intent, at most three CurrentInformation generations and two quality reviews across the entire job. No reset on correction. Selection HTTP attempt four is rejected before reservation and dispatch. Source reads, Commons metadata and image HEAD requests retain existing bounded adapters. No failed job or unused slot grants another run.

The real worker/database composition with synthetic HTTP proves: a source-named place absent from category results is resolved, route one receives a quality revision, route two uses a different itinerary, CurrentInformation completes, two quality reviews occur, and three linked licensed Wikimedia images pass HEAD. That maximum path uses **11 Google / 3 GraphHopper**, three selection turns, three CurrentInformation generations and two quality reviews. Trace counts equal database reservations. Separate cases prove a blocked fourth selection turn, one useful geometry correction, rejected second geometry, missing evidence, replay, concurrent reservation limits, expiry and start-reserve refusal.

| Evidence | Previous actual geometry job | Proposed path, synthetic proof only |
| --- | --- | --- |
| Selection | Four model turns; first route rejected, second rejected | Category search prefetched; at most three turns |
| Routes | `waypoint_not_reached`, then `excessive_backtracking` | First route and at most one measured correction |
| Providers | 7 Google / 3 GraphHopper, all HTTP 200 | Straight 8/2; geometry correction 9/3; maximum named lookup + quality correction 11/3 |
| Remaining stages | CurrentInformation, quality and media not reached | Complete current information, quality and linked licensed photos plus HEAD |
| Timing | Plan 124327 ms; whole job 144531 ms | Fixture milliseconds are **not** a real latency forecast |
| Result | FAIL; original first missed POI/geometry not preserved | Live success strictly below 120000 ms remains unproven |

## Cumulative ledger

| Ledger | Saved actual / previous ceiling | Proposed ceiling |
| --- | ---: | ---: |
| Consumed backend acceptance | 32 Google / 11 GH | History unchanged |
| New selection job | Absent | **11 / 3** |
| Backend acceptance ceiling | 37 / 11 | **43 / 14** |
| Dormant phone | 0/0 used, 12/3 reserved | 12 / 3 unchanged |
| All acceptance | 49 / 14 | **55 / 17** |
| Earlier non-acceptance consumption | 12 / 0 | Unchanged |
| All historical plus acceptance | 61 / 14 | **67 / 17** |
| Original global wave | 16 / 10, requests 2 | Unchanged |
| Explicit additive ceiling | 45 / 4 | **51 / 7** |

Actual historical usage before the new job is 44/11, of which 28/1 is additive. Full new backend usage would reach historical 55/14 and additive 39/4. Only later separately reviewed phone activation can reach historical 67/17 and additive 51/7. Original global counters remain 16/10/2 throughout. SQL requires zero non-acceptance GH. Existing reservation logic charges original GH only through ten, then the explicit additive ledger.

The ceiling increases by 6 Google / 3 GH because five old Google slots were left unused in a spent phase. Those five slots are not reusable authorization. **The complete new 11/3 job requires its own concrete human approval.** Phone quota is neither borrowed nor refreshed.

## Exact proposed action

1. Read-only current source, project, database and time preflight. Compare all seven phase rows and hashes with the saved geometry final receipt, verify all six result byte hashes, the dormant phone row and historical digests. Freeze the new `oldSevenRowsDigest` from that matching contemporary snapshot; retain the existing `oldSixRowsDigest` chain. Any mismatch stops.
2. Apply exact hashed `routeSelectionSetup.sql` once to project `mbvzwsrtqcrwhvykugcd`. It extends the phase CHECK, adds the selection 11/3/nine-minute CHECK and replaces the same two invoker guard bodies. No new table, role, policy, privilege, trigger, credential or change to the original wave guard. Historical backend bounds 12/4, 19/4, 22/5, 30/8 and 37/11 remain attached to their original phase sets. New bounds are backend 43/14 and all acceptance 55/17.
3. Apply the separately hashed activation SQL once. It pins proposal fingerprint, source tree, input, existing key and origin and inherits the fixed grant. Database time determines one nine-minute millisecond-exact expiry. Read it back with the frozen query. No parent result/counter or phone row is updated.
4. Use the frozen backend-only stage and deployment template once in existing Vercel project `prj_s58Xlu24J4AkuvUIjDaX5Uc454R7`, team `team_nvtnn3IzOLpftJqVS6hMkqCh`. Arguments include `--prod --skip-domain`, `vercel.route-acceptance.json`, `approved_selection_once`. Only the exact read-back expiry is dynamically bound. Source, caps, input and proposal fingerprint are immutable. Existing project rootDirectory null, protection `all_except_custom_domains`, public owner flags false and canonical deployment `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2` must match. No configuration or domain change. Credentials remain hosted and are not read/exported.
5. Create the exclusive dispatch marker immediately before the single CLI invocation. Unknown outcome requires read-only deployment recovery, never redispatch. Verify uploaded SHA1/modes and preserve one stored result, exact bytes/hash, provider attempts, private phase/geometry/quality/photo evidence and final ledger. Compare old seven/history digests again. FAIL or unknown result ends the action. Even PASS leaves phone dormant until separately coordinated activation.

The proposal fingerprint is not human approval evidence. Preserve the actual later human approval separately and link it to the immutable bundle. No external preflight was performed during this offline preparation.

## Fixed time and evidence gates

The inherited grant ends **2026-10-14T14:07:20.536Z**, 14 October 2026 at 16:07:20.536 Europe/Berlin. Never extend it. Activation creates at most nine minutes including upload, queue and build time. The existing 240-second worker abort and 30-second finalization reserve remain unchanged. Activation, locked claim and first reservation require 270 seconds remaining; worker pre-pool and pre/post-first-reservation checks enforce the same reserve. If a reservation commits before a failed post-reservation check, it remains charged and no HTTP is sent. No paid request starts after expiry. Result finalization retains the existing bounded expiry-plus-two-minute rule; that is not an HTTP extension. Insufficient deployment remainder stops the action without a new deployment or renewal.

Acceptance remains strict plan-plus-photo-check time below 120000 ms; this does not change the existing backend/native timeout settings. Actual remote intent, validated geometry and source evidence, checked quality, at least one linked licensed photo and successful reachability are required. Record missing photos without inventing coverage. A backend PASS is not an iPhone PASS.

Baseline write/totals prosrc MD5: `5eb6aa6b72f33523378a3510a199bbe6` / `73858db70f0109e7a21f5c44e2b15738`; original wave definition MD5 `d8b7ecca4776f5ae4346f9b16298da6d`. Exactly seven rows: six finished FAIL jobs at 2/1, 7/1, 3/1, 6/2, 7/3, 7/3 plus dormant phone. Latest result SHA256 `50c59769365844865e1c15867a1a39b8f2e5a9ee0eec307cb0b22c2b15c98d58`. All old result hashes and fixed grants are validated by SQL. No active leases or existing selection phase. Reapply, replay, history reset, changed source and reused approval fail. Existing runtime security checks verify RLS, ownership, privilege and trigger protections. The common advisory lock protects claims and cumulative reservations.

## Local validation

Credential-cleared Node 22 and PostgreSQL 17, LC_ALL=C. Run `runRouteSelectionPostgresTests.js` and the prior `runRouteGeometryPostgresTests.js` via `src/ownerAccess/`; both create and remove disposable localhost databases. Unit coverage uses `routeAcceptance.test.js`, `routeFailureDiagnostics.test.js`, `dynamicResearchSelection.test.js`. `scripts/check-javascript.js` checks all JavaScript files. Exact passing receipts, committed source/tree, SQL and activation hashes, source manifest, command template and stage are frozen in the private action bundle for Root review. No native source changes, build, push, merge, or external action is part of preparation.
