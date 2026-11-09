# One measured itinerary acceptance — offline proposal

Root reviewed product candidate `1e7918831ccbfad6756af46ecf747e3777b8421c` / backend tree `0edea1b47285b9a5ce52bc2d375ccfb42624b012`. This package changes only operator phase plumbing, local fixtures and this SQL proposal. Dynamic research, adapters, geometry, quality policy, private metric projection and native source remain byte-identical to that candidate. No new live authorization is implied.

The proposed goal is one full research → real GraphHopper route → current-information processing → independent quality review → licensed Wikimedia photo/HEAD acceptance, with bounded private request/usage/time measurements. A successful fixture is not live evidence. Unknown current conditions must remain explicitly unknown under the existing policy.

## Baseline and limits

Fresh read-only database evidence at 2026-10-14 09:02:21 UTC confirms nine finished backend jobs consuming 45 Google / 15 GraphHopper, plus a dormant phone row at 0 / 0. All ten rows and exact result bytes remain immutable. Ten-row digest: `2e4d5cd3beac240601e160bd26ec8d1e`; older nine-row digest: `1e964ffee0aba299cab7cbe4d11eae31`; non-acceptance history digest: `e5bafdcf58649b3b7aa15a3fcf6586fd`. Original global 16 Google / 10 GraphHopper / 2 requests and zero active leases are unchanged. The last source-context result SHA256 is `cee00e0b4bcd42eb77da41adb4e0b78b092971e33e369cb05679fe03c21e5871` (FAIL, first itinerary timeout, 4 Google / 1 GraphHopper).

| Scope | Before | Proposed ceiling |
| --- | --- | --- |
| New `itinerary_metrics` job | absent | 11 Google / 3 GraphHopper |
| Cumulative backend | 52 / 17 | 56 / 18 |
| Dormant phone | 12 / 3 | 12 / 3 |
| All acceptance including phone | 64 / 20 | 68 / 21 |
| Historical non-acceptance usage | 12 / 0 | unchanged |
| Effective historical total | 76 / 20 | 80 / 21 |
| Explicit additive allowance beyond original wave | 60 / 10 | 64 / 11 |

The new job is a full additional 11 / 3 authorization. The cumulative ceiling increase is only 4 / 1 because the spent old phase had 7 / 2 unused slots. Those slots cannot be reused, reset or treated as permission. Every previous phase cap remains in SQL; the old backend 52 / 17 bound remains attached to the old nine backend phases.

Caller stage maxima are intent 1 Google, initial research 2 Google, itinerary 4 Google, current-information 3 Google and quality 2 Google, all sharing the hard total of 11. GraphHopper allows geocode 1 plus route 2 (initial route and at most one correction), total 3. Stage maxima are not additive entitlements. Two sequential named resolutions plus a quality-requested correction needs 12 Google and deliberately fails closed within 11. There is no automatic retry, alternate job or refund on provider failure.

## Exact future action sequence

1. Root reviews the local action commit, frozen SQL and activation hashes, source manifest, read-only baseline and tests. A separate explicit human approval must bind the full additional job and ceiling change.
2. Refresh read-only DB/security/project/source/clock checks. Stop on any changed old row, result digest, revocation, flag, protection, canonical deployment, active lease or insufficient remaining time.
3. Apply the frozen setup SQL once. It checks exact prior guard hashes, spent results, ten-row digest and the fixed grant before changing the phase constraint and guards. No historical row is updated. Verify old rows and new guard hashes immediately.
4. Apply frozen `routeAcceptanceItineraryMetricsSQL` once. It appends only the new phase using the inherited grant and at most nine minutes. Bind exact stored expiry from the readback; never renew it.
5. At least 270 seconds must remain at activation, worker startup, claim and first paid reservation (240-second worker envelope plus 30-second receipt reserve). Fixed expiry is **2026-10-14T14:07:20.536Z**; it is not extended. The unchanged planning caps are 30 seconds per interaction, 150 seconds overall planner, 160 seconds native. Acceptance still requires plan duration strictly below 120 seconds.
6. Exclusively create the dispatch marker, then invoke the frozen backend-only Vercel argv once with `--prod --skip-domain --no-wait --json`. Only the verified exact expiry is substituted. A timeout or unknown CLI outcome never permits redispatch: recover read-only by deployment identity and verify every uploaded SHA1/mode.
7. Preserve one immutable actual result, provider counts, private numeric metrics and real source/geometry/current-information/quality/photo/HEAD evidence. FAIL or unknown stops. The phone remains dormant until actual backend PASS, endpoint/source/deployment review and separately coordinated native activation.

The frozen action plan in private evidence contains exact commit/tree, SQL/activation SHA256, project/team identities, argv, exclusive marker, stage path and file manifest. Project protection `all_except_custom_domains`, three public owner flags `false`, canonical deployment `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2`, domain, native tree and historical evidence remain unchanged. No push or merge.

## Offline validation

72 unit/diagnostic tests pass; new-phase PostgreSQL suite passes 14 tests with 34 synthetic composed worker scenarios; prior source-context PostgreSQL suite also passes 14 tests. All have zero failures/skips. Syntax checks 470 JavaScript files. Both PostgreSQL runs use disposable local clusters and synthetic providers, without external database credentials.

Tests include exact append/history preservation, wrong and reused identity rejection, concurrent claim exclusion, immutable results, atomic reservation rollback/races, 11/3 and cumulative 56/18 enforcement, inherited fixed deadline, missing 270-second start reserve, revocation, no FAIL replay, fake PASS/hash rejection, newest-source phone binding after PASS only, unchanged phone 12/3 and cumulative 68/21. Composed scenarios verify full route/media outcomes, correction and call-cap exhaustion, private exact request bytes after the worker transport wrapper, documented usage integers, missing usage on provider failure, no raw usage/signature leakage and no diagnostic fields in public planning results.

Preparation performed read-only database/security/project checks only. No external SQL mutation, activation, deployment, paid provider request or phone action has been executed for this proposal.
