# One route-correction acceptance — offline proposal

Root reviewed product commit `7ebdb796a07dae6a1bcb828294bf5503a4ceb2e1`, backend tree `fc1791757a1426b4b7a94dfb836b9b956f278b70`. This package adds only operator phase plumbing, local tests and SQL proposals. The complete reviewed product implementation, including candidate correction feedback, remains byte-identical. No execution authorization is implied.

The proposed action is one remote intent → research → real GraphHopper route → current information → independent quality → licensed Wikimedia photo/HEAD acceptance. At most one route correction; zero automatic retries. Previous live FAIL is preserved. Offline repair/tests do not prove a better live model decision or phone readiness.

## Verified baseline and proposed ceilings

Read-only database at 2026-10-14 11:34:51 UTC: eleven finished backend phases consume **52 Google / 18 GraphHopper**; phone remains dormant 0/0. Latest `intent_contract`: FAIL, 6/3, result SHA256 `9db6fb8a929434064a9c4a147bd20fda35a4e6a6fba86d97d13741ec94c21967`. Twelve-row digest `fe5282e748f2563cb123466d78eb1bad`; eleven-row digest `eb1acc00bb70d39c604e7b12def619ca`; non-acceptance history `e5bafdcf58649b3b7aa15a3fcf6586fd`. Exact result bytes valid, zero active leases. Original global counters unchanged: 16 Google / 10 GraphHopper / 2 requests.

| Scope | Existing ceiling | Proposed ceiling |
| --- | --- | --- |
| New `route_correction` job | absent | 11 Google / 3 GraphHopper |
| Backend cumulative | 57 / 18 | 63 / 21 |
| Dormant phone | 12 / 3 | 12 / 3 |
| All acceptance including dormant phone | 69 / 21 | 75 / 24 |
| Historical non-acceptance consumption | 12 / 0 | unchanged |
| Effective historical ceiling | 81 / 21 | 87 / 24 |
| Explicit allowance beyond original 16/10 wave | 65 / 11 | 71 / 14 |

Actual historical consumption is 64/18, including 48/8 beyond original 16/10. Full new backend would reach 63/21 acceptance or 75/21 historical (59/11 beyond original), before any phone work. New cumulative ceilings increase by 6/3. The entire new 11/3 needs direct fresh human approval; old unused 5/0 is not retry permission. Previous phase caps remain enforced, and no completed result or counter may be reset, resumed or overwritten.

Stage maxima share the hard 11-Google total: intent 1, initial research 2, itinerary 4, current information 3, quality 2. GraphHopper total 3: geocode 1 + route 2. Stage maxima are not additive permissions. Two sequential named resolutions plus a quality-requested correction requires 12 Google and deliberately fails closed under 11.

## Execution proposal, not execution

1. Root reviews the exact frozen source, SQL, activation, manifest, argv and tests. Only after that obtain fresh direct human approval **in this Backend chat**, for the exact action and cumulative ceiling increase. Cross-chat review or remaining capacity is not authorization.
2. Refresh read-only source/DB/security/project/clock checks. Match all twelve old rows/results, identities, fixed grant, guard hashes, original/global/history counters, zero leases, domain and protection. Mismatch or insufficient time stops.
3. Apply frozen setup once, verify all old rows and new guard hashes. The proposal only updates phase constraints and guards; it retains old rows and cumulative caps.
4. Apply frozen activation once to append only `route_correction`, bound to the consumed `intent_contract` FAIL, new reviewed source and approval hashes. Read back the exact expiry; never renew or recalculate it.
5. Fixed grant remains **2026-10-14T14:07:20.536Z / 16:07:20.536 Europe/Berlin**. Activation is at most nine minutes capped by that grant. At least 270 seconds must remain at activation, worker start, claim and first paid reservation, for the existing 240-second worker plus 30-second result reserve. Queue/upload/build must fit. No extension is proposed.
6. Exclusively create the one-dispatch marker, then run frozen argv with `--prod --skip-domain --no-wait --json` exactly once. The only dynamic value is the exact database expiry. Unknown outcome retains the marker and permits read-only recovery, never redispatch.
7. Verify all hosted source SHA1/modes and preserve one exact result/hash, counters/trace and route/quality/photo/HEAD evidence. FAIL or unknown stops. Phone remains dormant until real backend PASS and separately coordinated matched endpoint/source/deployment review and activation.

Project protection remains `all_except_custom_domains`; three public owner flags remain false; canonical deployment remains `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2`. No native changes, push, merge or domain switch.

## Focused offline verification

23 operator unit tests and 14 disposable PostgreSQL tests pass without failures/skips. The latter includes 37 composed worker scenarios, now asserting actual candidate-length/waypoint/unverified-stop/required-ID feedback on the wire, followed by one correction, independent quality and licensed photo/HEAD fixtures. It covers 11/3 and cumulative 63/21, all-phase 75/24, fixed grant, immutable history/results, claim/reservation races and rollback, expired/revoked/identity rejection, fake PASS, newest-source phone binding and inability to replay consumed phases. All upstreams are synthetic; no real provider calls occur.

Unchanged product regressions are covered by Root's accepted product receipt; this package does not repeat them. A frozen action receipt records current syntax checks, exact test logs, source manifest and hashes. No live mutation or new user approval request occurs during preparation.
