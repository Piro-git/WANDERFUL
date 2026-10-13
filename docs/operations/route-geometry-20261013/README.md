# One geometry-fix acceptance job — proposed, not authorized

Base product fix: `8579f7ccc980ca3d2818d51ee6252e426ed56411`, independently reviewed by Root with no blocking finding. This package prepares a single new `geometry` job after the five spent backend jobs. It does not recycle a phase or authorize SQL, deployment, paid calls, domain changes or native work. A new specific human approval of the immutable private action bundle is required after Root's review.

## Minimal bounded provider allocation

| Purpose | Maximum Google calls |
| --- | ---: |
| Remote intent | 1 |
| Initial grounded search and readback | 2 |
| Itinerary turns: up to three before measurement and one correction | 4 |
| Current information for the measured corridor: search/read/extract | 3 |
| Quality review, including a review after one quality-led correction | 2 |
| **Job ceiling** | **12** |

GraphHopper: one geocode plus at most two route calculations = **3 calls**. This permits one useful correction. Commons metadata, source documents and image HEAD checks use their existing bounded adapters; they do not consume Google/GraphHopper slots. All Google HTTP calls, including auxiliary search/read/extraction and any attempted retry, pass through the same transactional reservation. The planner shares eleven generation reservations after the single intent call, with current-information max3 and quality max2 for the entire job. These are not reset on revision. The new operator flag additionally rejects a fifth itinerary HTTP call before reserving or sending it. This allocation defines a feasible bounded path, not a promise that an arbitrary model conversation will succeed. Failure does not replenish any reservation.

The composed PostgreSQL/HTTP fixture proves a backtracking rejection followed by a different measured route, current information, quality and three licensed linked Commons photos/HEAD200 with10Google/3GraphHopper. A separate maximum path uses an extra initial lookup and quality-led correction: **12/3**, four itinerary turns, three current-information generations and two quality reviews. The stored provider trace counts equal the database reservations. An excessive itinerary path stops at four paid itinerary turns with no hidden fifth call. Rejected second geometry and unavailable photos remain failures.

## Cumulative accounting, including historical consumption

| Ledger | Before | After proposed ceiling |
| --- | ---: | ---: |
| Actually consumed backend acceptance | 25 Google / 8 GH | unchanged history |
| New single geometry job | absent | 12 / 3 |
| Cumulative backend acceptance ceiling | 30 / 8 | **37 / 11** |
| Dormant phone allowance | 12 / 3 | **12 / 3**, unchanged and gated |
| All acceptance phases | 42 / 11 | **49 / 14** |
| Historical non-acceptance consumption | 12 / 0 | unchanged |
| Historical plus all acceptance ceiling | 54 / 11 | **61 / 14** |
| Original global wave limit | 16 / 10, requests2 | unchanged |
| Explicit additive maximum | 38 / 1 | **45 / 4** |

Before the new job, actual historical paid consumption is37Google/8GH:12 earlier Google plus25 acceptance Google. Original global counters are16Google/8GH/requests2. At full backend usage, they become16/10/2; actual additive usage becomes33Google/1GH. Only a later separately reviewed native activation could consume the reserved phone12/3, reaching additive45/4. Every accepted GH up to10 charges the original counter; GH11–14 charge only the explicitly increased additive ledger. SQL proves non-acceptance GH exactly0, which makes this split valid.

The five old unused Google slots are arithmetic headroom in a spent phase, not a job or replay permission. The new ceiling rises only7Google because the historical actual25 replaces the former possible30 when deriving37. **All12Google/3GH of the new job still require approval.** Phone quota is not borrowed, increased or refreshed.

## Exact mutations to be reviewed

1. Apply the exact hashed `routeGeometrySetup.sql` once to existing Supabase project `mbvzwsrtqcrwhvykugcd`. It adds only `geometry` to the existing phase CHECK, adds its12/3/9minute CHECK, and replaces the same two existing invoker guard bodies. No new table, role, policy, trigger, privilege, credential or original global-wave guard. Existing12/4,19/4,22/5 and30/8 bounds stay attached to their historical phase sets. New backend37/11 and all-phase49/14 checks are explicit.
2. Apply the exact separately hashed activation SQL once. Its immutable approval fingerprint, backend tree, input, key and origin are pinned in the private action bundle. It inherits the existing grant and inserts one new zero-usage phase. The SQL uses the database clock to set a nine-minute execution window, truncated to exact milliseconds and capped by the inherited grant. The SQL bytes do not change after human approval. Read that inserted absolute expiry and pass it unchanged to the worker. Parent results, counters and dormant phone row are not updated.
3. Deploy the exact source once to existing Vercel project `prj_s58Xlu24J4AkuvUIjDaX5Uc454R7`, team `team_nvtnn3IzOLpftJqVS6hMkqCh`, using the backend-only staging root, `--prod --skip-domain`, `vercel.route-acceptance.json` and `WANDERFUL_ROUTE_ACCEPTANCE=approved_geometry_once`. Existing project rootDirectory is null for this staged backend root. No project configuration, build-hook, canonical alias or domain is changed. Existing production credentials remain in the host and are not read/exported. Public owner flags remainfalse; normal builds remain inert.

The exact future command arguments are a frozen template whose only post-activation binding is the validated absolute expiry from that row. No source, cap, grant, input or approval fingerprint is substituted after review. An uncertain deployment response requires read-only recovery, never another dispatch. Failure ends the job even with remaining slots.

## Time window and paid-start preflight

Inherited grant: **2026-10-14T14:07:20.536Z**, **14 October2026 16:07:20.536 Europe/Berlin**. This timestamp is not renewed. Setup checks every old row against it and validates the exact SHA256 of each stored result byte string.

The **nine-minute window starts at SQL activation and includes upload, queue and deployment/build time**. This does not create nine minutes of provider work. The existing whole-worker abort timer remains240seconds; native route/photo acceptance remains strictly below120seconds. Reserve another30seconds for result finalization. Activation requires at least270seconds of inherited grant. A read-only database check inside the locked claim transaction requires at least270seconds before creating the job. The first reservation repeats that read-only database check. The worker also checks the reserve before constructing a database pool, immediately before claim and before/after its first paid reservation. If the first reservation commits but the post-reservation clock check fails, the committed reservation remains charged with a null-status trace and no HTTP dispatch. After work starts, the existing abort signal and expiry guard run before each reservation/upstream request; no paid request may start after expiry. Failed HTTP attempts remain charged.

If deployment leaves less than270seconds, the worker refuses paid work. Do not deploy again or renew the window without a newly reviewed action. The later successful/failing result is persisted once under the existing bounded finalization rules. The30-second reserve is an operational allowance, not a guarantee against arbitrary database outages.

The previous plan reached its final routing rejection at110462ms; CurrentInformation/Quality/Wikimedia were still uncompleted. The full success path under120seconds is therefore an explicit acceptance criterion, **not proven by this preparation**. Per-attempt geometric evidence and closed per-phase durations from the reviewed fix must be preserved in the result. Millisecond fixture timing is not live latency evidence.

## Preflight and invariants

Expected initial write/totals prosrc MD5: `af53450edc214497b6dd0ac7015b7056` / `97cc03f41e05a2bb1df1ce3e107c25b6`. Original wave definition MD5: `d8b7ecca4776f5ae4346f9b16298da6d`.

Exactly six rows: five finished FAILs at2/1,7/1,3/1,6/2,7/3 plus untouched phone0/0. Last result SHA256 `cefd52de281a1d99cb0d29dc8a1d1261f944d45ac04e9ed64047873044b4369c`; all earlier result hashes are pinned in SQL. Setup also requires original global16/8/2, no active leases, no existing geometry phase, exact fixed grant and valid stored result bytes. Reapply/reinsert/reset/changed-source/reused-approval operations fail. The common advisory lock protects cumulative reservations and the one-time claim. All prior history tables remain unchanged.

After human approval, execute the read-only `preflight.sql` and compare its complete phase metadata to the saved final revision receipt. Freeze `oldSixRowsDigest` before mutation; compare after setup, activation and completion. The prior-five digest links the original five-row evidence. Check table RLS/ownership/runtime privileges plus the exact functions and trigger protection through existing runtime security checks. Also verify clean pinned commit/tree and upload SHA1/modes, production protection `all_except_custom_domains`, canonical deployment `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2`, rootDirectory null, and public owner flagsfalse. Do not infer contemporary external state from old receipts; any mismatch stops the action.

No parallel job is allowed: old rows are finished, phone cannot activate before genuine new PASS, the new phase is unique and claims are atomic. No old consumed phase can be reused. A new phase's failure does not unlock the phone. Original phone approval/source columns remain unchanged; only its effective source binding follows the newest phase after the independent PASS-and-native-approval gate.

## Acceptance and offline checks

Acceptance preserves the existing rules: actual remote intent, validated GraphHopper route and grounded sources, a complete/partial checked quality decision, at least one genuinely linked licensed place photo, successful image reachability and total plan/photo check time<120000ms. Record all photo counts and missing photos; do not imply that every requested picture exists. Record geometry, stats, quality, immutable result bytes/hash, provider trace, private attempts/phases, final counters and unchanged history digests. A backend PASS alone is not an iPhone PASS or a canonical deployment change.

Use credential-cleared Node22 and PostgreSQL17 with `LC_ALL=C` for local tests. New runner: `node src/ownerAccess/runRouteGeometryPostgresTests.js`; it creates/deletes a localhost-only disposable database. Also run `runRouteRevisionPostgresTests.js` for the previous phase, `node --test test/routeAcceptance.test.js test/routeFailureDiagnostics.test.js`, and `node scripts/check-javascript.js`. The private bundle pins the committed source and exact test receipts. Synthetic HTTP fixture data is never represented as live evidence.
