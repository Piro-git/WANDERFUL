# Loop feedback full acceptance proposal — 2026-10-14

OFFLINE proposal only, pending Root action review and new direct human approval. Product fix `359157569e345d443d26a65c268d98f4b9a3403b` passed Root review. This package does not itself authorize SQL, activation, deployment, paid calls or phone use.

## Exact scope

Run the existing full `runReviewedRouteAcceptance` worker exactly once under a new `loop_feedback` phase and `approved_loop_feedback_once` flag. Preserve the fixed approximately15km Ilsenburg input, SHA256 `c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae`. Product code, acceptance predicate, provider contracts and native code remain identical to the reviewed product commit. Only phase admission/accounting/activation and tests are added.

The complete path remains remote intent, start geocoding, grounded Search/Read, mapped names, initial real route and at most one correction, current information, quality review, matching Wikimedia metadata/license and actual image HTTP200. PASS additionally requires planner plus image checks strictly below120000ms. Required stops, geometry, distance and safety/uncertainty checks remain strict. The240second worker abort does not relax the native120second acceptance limit. No isolated diagnostic run or retry.

| Stage | Google maximum | GraphHopper maximum |
| --- | ---: | ---: |
| Intent | 1 | 0 |
| Geocode | 0 | 1 |
| Initial Search/Read | 2 | 0 |
| Selection/resolution/route/correction model turns | 4 | 0 |
| Real initial and corrected route | 0 | 2 |
| Current-information Search/Read/extraction | 3 | 0 |
| Initial/final quality review | 2 | 0 |
| Total | 12 | 3 |

Existing bounded Overpass, Wikidata and Wikimedia pipelines remain unchanged; at most three final image HEAD checks. The complete12/3 composition is tested with sequential names, quality-requested correction and final images. Another synthetic worker case persists simultaneous waypoint and backtracking feedback, actual serialized model request byte counts and measured local turn durations through the durable result. Synthetic timings do not predict live latency.

## Caps and preserved history

Backend actual63Google/22GraphHopper. Current backend ceiling69/22 leaves6/0; unused slots do not authorize another job. Proposed backend ceiling75/25 and ceiling including dormant phone87/28: **increase +6Google/+3GraphHopper**. New phase ceiling12/3. Phone12/3 stays unused/inactive. Earlier non-acceptance history12/0 stays unchanged: historical actual75/22, maximal historical after backend87/25, historical combined ceiling99/28. Original global16/10/2 remains unchanged; additive ceiling83/18.

All15 existing rows, result bytes/hashes, counters and grants are preserved. Setup requires count15, exact old14-row digest `bb258a74c1ec715c3b5c94bc1ef62aea` and exact fifteenth `full_route` row digest `3063d38fca3cd1fa4e914ebe40fd8594`. Together these bind the full existing set. The fifteenth digest was computed locally with PostgreSQL JSONB from its already frozen result and metadata, not from a new external read. The prior actual FAIL result hash is `1afdc96a475d0218b239e0d06a435fd60b2cb9db53269937b438c924b56a024c`; it is an immutable prerequisite, never rerun or edited.

## Time and fail-closed rules

New phase deadline remains **14 October2026,18:00Berlin /16:00UTC**, identical to `full_route`. No extension. The old14 grants remain14:07:20.536UTC, including phone. One activation lasts at most9minutes and cannot exceed16:00UTC. Claim and first paid reservation require270seconds remaining (240second worker plus30second receipt reserve). Queue/build delay losing this reserve stops before paid work. No renewal, second dispatch or automatic recovery call.

Before execution, revalidate all source hashes, old15rows/result hashes, guards, history/security, active-key binding, zero leases, canonical deployment, protection, disabled public flags and time. Saved external evidence is dated; fresh read-only checks are mandatory after approval. Root/human review and safe execution must fit the existing deadline. Otherwise remain prepared and stop.

Apply the exact reviewed setup SQL once, verify invariants, insert one bound activation, read its exact expiry, then create an exclusive dispatch marker and invoke one Vercel `--prod --skip-domain --yes --no-wait --json` deployment with the existing acceptance config. Only expiry is late-bound from the exact row; source/input/approval are frozen. No domain/protection/public-flag changes, credential reads/export or push. Unknown dispatch/reservation outcome means read-only reconciliation, never retry.

Preserve the immutable result, paid ledger and source inventory. Check every uploaded SHA1/mode against the manifest and independently recompute acceptance. Private evidence contains only existing closed metrics, phase times/bytes and validated outcome fields, not raw provider bodies or URLs. Root reviews actual PASS/FAIL. Phone selectors/activation remain unchanged and blocked even after this phase passes; this package grants no phone use.

## Offline validation and open limits

- 75 targeted unit/composition tests passed, zero failures/skips.
- 38 disposable PostgreSQL tests passed, zero failures/skips: seven new guard cases, eight new full-worker scenarios, all prior full/route/diagnostic cases retained. Exact source/input/expiry/key, exclusive concurrent claim,12/3 reservation races, rollback,75/25 totals, immutable history/result, exhausted/expired/revoked grants, predecessor revocation and phone block are covered.
- JavaScript syntax:491 files, zero failures.
- The product review separately checked384 focused tests; Root independently ran85.

No fresh external calls or mutations were made while preparing this package. No historical first-route geometry exists to replay; selected stop does not establish a user-required stop. The fix makes independent feedback available and removes obsolete snapshots, but live candidate quality and native timing remain unproven. No generic400 repair claim. A new failure stops with its evidence and consumes this one-shot authorization.
