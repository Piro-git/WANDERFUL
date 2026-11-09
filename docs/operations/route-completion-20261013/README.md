# One complete acceptance after planner repair — offline proposal

No external execution is authorized by this package. No migration, activation, deployment or provider call has been performed during preparation. Root independently reviewed the planner repair in `7ca3c49ef68d26186c58543eb47e53b9cc13ee35`; this package adds only its concrete once-only execution binding. The old exact live failure remains unknown.

## Exact allowance requested

**One new backend run: at most10 Google calls and2 GraphHopper calls.** The already consumed backend acceptance attempts total9Google/2GraphHopper. Therefore the new cumulative backend ceiling is19Google/4GraphHopper, an increase of **7 Google and0 GraphHopper over the formerly authorized12/4 ceiling**. All10 new Google attempts require the new explicit once-only authorization: the nominal remaining3 slots do not reopen any spent job.

| Phase | Used | Maximum further |
| --- | --- | --- |
| Original operator, immutable FAIL | 2Google /1GraphHopper | 0 |
| First continuation, immutable FAIL | 7Google /1GraphHopper | 0 |
| Proposed completion | 0 | 10Google /2GraphHopper, once |
| Existing dormant phone | 0 | 12Google /3GraphHopper, only after successful reviewed completion |
| All acceptance phases | 9Google /2GraphHopper | Maximum total31Google /7GraphHopper |

This is the smallest ceiling covering the verified multi-step case with an additional named-place lookup. The mandatory two-tool case uses9Google; search→named no-match→route uses10. Breakdown: intent1 + initial search/read2 + planning interactions2–3 + current-information search/read/extraction3 + quality review1 =9–10Google. GraphHopper: geocode1 + geometry1 =2. Commons metadata/images do not use Google/GraphHopper quota; existing bounded enrichment/photo lookups (max3 each) and at most3 image HEAD checks remain.

The worker uses9 planner generations plus intent1, one route attempt plus geocode1. No geometry retry or quality-driven second route is funded in this minimal run. An invalid first route, unfinished itinerary, exhausted turns, missing evidence/photo, timeout or required quality revision still yields FAIL; no quality gate is relaxed to fit the budget. At least one valid full route is possible within this ceiling, not guaranteed. Adding capacity for speculative further turns/revisions is deliberately outside this proposal.

## Known baseline and immutable binding

The last independently verified live state is from2026-10-13: original global windows Google16/GraphHopper2/requests2, no active leases, phone dormant0/0. Google16 includes only the first4 acceptance attempts;5 further acceptance Google attempts are already explicit additive spend. Thus current total accounted Google is21 (12 earlier +9 acceptance), not16. After this proposed run at cap:31 total accounted Google (12 earlier +19 acceptance). Including later full phone allowance:43 (original16 +27 additive). Original Google16/GraphHopper10 guard and requests2 remain unchanged; additive columns make all spend visible.

The two existing immutable result digests are:

- operator `b627ac2321403a3747b3f8222261890859acab7a7df3de37dce5ba7fa32532b4`
- continuation `c40c9e82ce621cb0773e16cb7c4b25be68481edd7e03c8e013d52a3f86b52a7d`

The inherited grant deadline is **2026-10-14T14:07:20.536Z**. Neither SQL nor activation extends it. The actual execution timestamp is frozen only after authorization, with a<=10-minute window (normally9 minutes) wholly inside that deadline. Worker wall timeout remains4 minutes; route-plan/photos acceptance remains<120 seconds. If the inherited deadline has expired, stop and report it; this package must not renew it silently. Existing device/key/session expiration and revocation checks remain.

## Minimal SQL/runtime delta

`routeCompletionSetup.sql` reuses `wanderful_owner_budget_v1.route_acceptance`. No new table, column, role, policy, trigger or privilege. Expand the phase CHECK for one `completion` primary-key row, add10G/2GH/10-minute CHECK, and replace the two existing write/totals function bodies. Preserve their identities, invoker security, pg_catalog search path, row-level security and immutable history.

Migration requires exact3-row baseline, both finished FAIL digests/counters, untouched phone, no revocations/active leases, unexpired inherited grant, global16/2/requests2, previous guard source MD5write `c01f8ddadeb9368decec5ff9f2e01e07`, totals `a1d418f51d1ed3fc7699bdc72b30675f`, original wave function MD5 `d8b7ecca4776f5ae4346f9b16298da6d`. It changes no existing row. The old operator+continuation12/4 guard is retained; a separate all-backend19/4 check and all-acceptance31/7 check bound the new addition.

Pure `routeAcceptanceCompletionSQL` appends one unused completion row with a new approval hash and reviewed backend tree; input/key/origin/grant deadline must match the consumed continuation. Every previous backend/approval identity is forbidden as the new execution identity. Both historical results remain immutable. One claim, one result, immutable source/expiry, exact+1 reservations, per-phase caps, no resets/refunds/phone borrowing. The original Google window remains16; all new Google is accounted additively in this row. GraphHopper increments must remain paired with the original window.

The same existing worker and explicit `backend/vercel.route-acceptance.json` are reused with `WANDERFUL_ROUTE_ACCEPTANCE=approved_completion_once`. Default build stays inert. No new runtime endpoint/infrastructure. All planner diagnostics from the independently reviewed repair persist unchanged.

Phone stored grant/source/approval columns remain byte-for-byte unchanged. Effective runtime identity resolves to the newest immutable completion row, and activation requires its successful result plus a separately bound Root approval. Old-source runtime identity is rejected. No phone activation occurs in this proposal or the backend worker.

## Concrete future action for review and explicit approval

1. Verify the final commit/backend tree and exact SQL/worker/activation/config hashes in the private action receipt. Fresh read-only live preflight must match baseline above, exact result bytes/hashes, no completion row, original grant valid and dormant phone. Verify canonical deployment remains `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2`, protection enabled and3 public owner flags false.
2. After explicit authorization for this exact new SQL and10G/2GH run, apply `routeCompletionSetup.sql` once through `supabase.apply_migration` to existing project `mbvzwsrtqcrwhvykugcd`, migration name `route_acceptance_single_completion_20261013`. Read back function/constraint hashes and compare every old row/result unchanged.
3. Freeze the concrete human approval, final source, both parent-result hashes, fixed inputSHA `c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae`, existing key/origin, inherited deadline,10/2 run cap,19/4 backend cap and fresh<=10-minute expiry. Generate and inspect/hash the exact `routeAcceptanceCompletionSQL` before executing it once. Never reopen earlier jobs.
4. Export that commit to a fresh stage and verify the upload manifest. In existing Vercel project `prj_s58Xlu24J4AkuvUIjDaX5Uc454R7`, use explicit `vercel.route-acceptance.json` and once-only opt-in, four existing public WANDERFUL_ACCEPTANCE bindings and existing secure runtime credentials. Deploy once with `--prod --skip-domain`. No domain/alias change, new project or global build-hook change. Record dispatch identity first; unknown outcomes require read-only recovery, never resubmission.
5. Read back exact result bytes and verify hash, actual provider attempts, complete schema3 route/geometry/statistics, valid sources/current-information/quality and at least one genuinely linked licensed Wikimedia image with HTTP200 image MIME. Missing additional photos remain explicit. A stored successful outcome plus independent Root review is required before any separate native activation. HTTP200/build alone never equals PASS.
6. Preserve immutable receipts, actual upload hashes/modes, unchanged canonical alias/protection, original/result row digests and cumulative accounting. On FAIL report exact closed diagnostics and stop. Unused calls do not authorize a rerun.

## Offline evidence

301 focused fixtures;10 new disposable-PostgreSQL tests;10 prior-continuation PostgreSQL regression tests;441 syntax files: all pass, no failures/skips. Credential-cleared Node22.22.3, PostgreSQL17 temporary loopback only (LC_ALL=C LANG=C). No current live readback was needed or performed; baseline is explicitly dated and must be rechecked before execution.

The new PostgreSQL suite builds historical consumption through the real earlier guards, consumes synthetic2/1 and7/1 FAIL jobs, and confirms the production SQL rejects their unreviewed digests. Only in the local fixture are the two actual parent-result digests and the previous write-function digest (changed by the first synthetic result substitution) replaced with corresponding synthetic values. No other production SQL behavior changes. All historical rows and the original wave guard are compared after every case.

Cases cover source/approval reuse, key mismatch, deadline renewal attempt, one append/migration replay, racing/wrong-source claims,10/2 and19/4 caps, disabled guards/privileges, unpaired GraphHopper, no phone borrowing, immutable hash-checked result, FAIL dormant, PASS newest-source phone under31/7, actual expiry/revocation and18 full worker scenarios. Full worker cases include the reviewed17 scenarios plus a successful one-photo case that preserves `placesWithoutPhoto=2`. Baseline source/quality/geometry checks are not weakened; genuine unexpected exceptions persist only closed diagnoses.

See private `backend-route-completion-action-plan-20261013.json` for immutable source and test hashes. This is an execution proposal, not a live repair claim or a renewed authorization.
