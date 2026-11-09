# One remaining-budget continuation — offline proposal, 2026-10-13

No migration, activation, deployment, provider call or phone activation is executed by preparing this package. Root must independently review the concrete source/SQL/action binding before any external execution. The prior approval and old completed operator job are not automatically reused.

The last real run at commit90f3d30 consumed2 Google and1 GraphHopper (geocoding only), ending with FAIL and result SHA256 `b627ac2321403a3747b3f8222261890859acab7a7df3de37dce5ba7fa32532b4`. Global original counters are14G/1GH/requests2. Google returned HTTP200/STOP with2 queries,5 sources,7 supports and4731 attribution bytes. The stored error is `web_generate_validation/web_limits_exceeded`. No raw response was retained to conclusively distinguish readback source count from parser text/block/citation limits. More than3 cited URLs is a well-supported hypothesis, not a proven exact cause. Neither real geometry nor Wikimedia images were reached.

The source-selection fix fully validates discovery and selects at most3 exact cited URLs in first-appearance order; raw model Content/signatures, original request and actual attribution remain unchanged. Final citations outside that selected read set still fail. A new closed `diagnosticLimit` distinguishes `cited_blocks`, `text_characters`, `citation_count` and legacy `readback_sources` without logging query values, source text or prompts. An end-to-end synthetic failure verifies that the specific limit survives into the private persisted worker result.

## Minimal database change

Use the existing private `wanderful_owner_budget_v1.route_acceptance` table. Add no table, column, role, policy or privilege. `routeContinuationSetup.sql` expands only its phase CHECK to permit one `continuation` row, adds the lower10G/3GH/10-minute CHECK, and replaces the existing write/totals guard bodies while preserving existing trigger identities, invoker execution and pg_catalog search path.

The migration refuses any baseline except the reviewed parent FAIL/result hash,2G/1GH, unchanged existing guards, untouched dormant phone and no active leases. Its known guards must match original wave MD5 `d8b7ecca4776f5ae4346f9b16298da6d`, current totals source MD5 `039f5c3022a7d3a5aa9870d32f7021bb` and acceptance write source MD5 `35a4bde62c26955c5afb94eb16aaa810`.

The separate pure `routeAcceptanceContinuationSQL` generator appends one row with a fresh concrete approval hash, the reviewed new backend tree and a fresh<=10-minute execution deadline. It inherits input/key/origin bindings and the EXISTING grant deadline from the finished operator. Actual old grant deadline is2026-10-14T14:07:20.536Z; preparation does not extend it. A row cannot renew, change parent identity, reuse the old backend/approval or overwrite any completed result. Phase primary key and immutable claim/result transitions prevent repeated starts or grants.

## Cumulative limits and source binding

| Phase | Already used | Maximum further |
| --- | --- | --- |
| Finished operator | 2Google /1GraphHopper | 0 |
| One continuation | 0 | 10Google /3GraphHopper |
| Dormant phone | 0 | 12Google /3GraphHopper, only after reviewed continuation PASS |

Finished operator plus continuation must remain<=12G/4GH. Total acceptance rows must remain<=24G/7GH. Original Google counter rises14→16 for only the first2 continuation attempts; later attempts remain visible in the explicit additive accounting. Original16G/10GH guard, requests2 and all historical rows/results remain unchanged. No refund, reset, borrowed phone budget or hidden retry.

The worker reuses the existing implementation and explicit one-off Vercel config. New opt-in `WANDERFUL_ROUTE_ACCEPTANCE=approved_remaining_route_once` selects the continuation row, max10G/3GH, planner generations9 (plus intent1) and at most2 route calls (plus geocoding1). The normal complete composed path remains9Google/2GraphHopper; the remaining budget gives limited room for revision, with all quality and disclosed-ID gates retained. Data/provider failure may still prevent acceptance. No diagnostic-only run replaces the complete attempt.

Phone is never activated by migration or worker. Its stored old grant/source/approval columns remain byte-for-byte unchanged. After Root-reviewed continuation PASS only, its EFFECTIVE execution approval/backend binding resolves from the immutable continuation row; the existing phone activation hash still binds that source-specific review. Old-source runtime configuration is rejected. Existing native session/P256/lease admission and12G/3GH limits remain. Thus the new source can later be tested without rewriting the historical phone grant identity. This is preparation of that conditional binding, not authorization to activate it now.

## Concrete future action to review

1. Independently verify commit/backend tree, SQL/worker/activation/config hashes, exact parent result hash and previous immutable row digest. Read-only confirm14G/1GH/requests2, parent spent2/1, phone dormant0/0, no continuation row, no active leases and original grant still valid. Verify canonical remains `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2` and public owner flags false/protection enabled.
2. With specific authorization for this new SQL, apply exactly `routeContinuationSetup.sql` once to existing project `mbvzwsrtqcrwhvykugcd`. Read back constraints/guards and verify old rows/result bytes unchanged.
3. Freeze an approval record containing new source commit/tree, parent result hash, fixed public input SHA256, existing key/origin, inherited grant deadline, max10G/3GH and execution deadline. Generate exact insertion SQL with `routeAcceptanceContinuationSQL`; hash/review it before executing. Insert one unused continuation row. Do not reinsert/reopen the old operator.
4. Export the reviewed commit to a fresh directory; confirm the actual upload manifest. In existing Vercel project `prj_s58Xlu24J4AkuvUIjDaX5Uc454R7`, select the existing `vercel.route-acceptance.json` explicitly. Deploy once with `--prod --skip-domain`, new continuation opt-in and the four existing public WANDERFUL_ACCEPTANCE binding variables. Use existing cloud credentials securely. No project-wide build hook, domain change or new project. Capture dispatch identity before polling; unknown outcomes require read-only recovery rather than resubmission.
5. Read back the single result and verify its SHA against exact stored bytes, route/quality/source evidence and licensed linked Wikimedia photos plus image reachability. Preserve precise closed diagnostics on FAIL. Prove actual uploaded source/modes and unchanged canonical alias/protection. Compare all historical operator/earlier rows verbatim. Phone remains dormant until Root separately reviews successful actual output.

## Offline evidence

The disposable PostgreSQL tests reconstruct historical spent phases through their real guards, then create a synthetic completed2G/1GH operator. Production SQL first rejects its unreviewed result SHA. Only in the disposable fixture, the two occurrences of the expected public production result digest are replaced with the synthetic result digest; no other SQL behavior is changed. This keeps private runtime payloads out of source/tests.

Tests exercise append-only activation, preserved rows/deadline, racing claims, wrong source/input/expiry, original counter14→16, exact remaining10/3 cap, no phone borrowing, unpaired charges, bad privileges/disabled guards, immutable hash-checked result, FAIL keeping phone dormant, reviewed PASS resolving the new phone source with whole24/7 ceiling, revocation, and full composed synthetic HTTP using five search sources. Negative complete-worker scenarios cover missing query evidence, missing photo and specifically identified text limit. Credential-cleared local PostgreSQL only; no live provider fixtures.
