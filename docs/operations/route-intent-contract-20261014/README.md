# One intent-contract route acceptance — offline proposal

Root reviewed product commit `a97a92bbb4097775c865eec0102184d40eeb0aa3` / backend tree `e809a4608afc9db5f405c56455be60f38dff4e6d`. This package adds only operator phase plumbing, local tests and SQL proposals. Intent parsing, diagnostics, research, routing, quality, metrics and native product source remain byte-identical to that reviewed candidate. No execution authorization is implied.

The proposed action is one complete remote intent → research → GraphHopper route → current-information processing → independent quality review → licensed Wikimedia photo/HEAD acceptance. At most one route correction is allowed. The previous HTTP-200 intent failure remains unexplained; the reviewed product fix adds precise closed private diagnostics for a future failure. Offline fixtures do not prove a live route or iPhone readiness.

## Confirmed baseline and proposed limits

Read-only database observations at 2026-10-14 10:14:05/18 UTC confirm ten finished backend jobs consuming **46 Google / 15 GraphHopper**, plus dormant phone 0/0. The latest `itinerary_metrics` result is FAIL, 1/0, SHA256 `f88bc5c0711351dc6a71c5029f27d3db4d8bec2f4b9bc0c41641e0a316178e6e`. Eleven-row digest: `eb1acc00bb70d39c604e7b12def619ca`; previous ten-row digest: `2e4d5cd3beac240601e160bd26ec8d1e`. Historical non-acceptance rows: `e5bafdcf58649b3b7aa15a3fcf6586fd`. Exact result hashes are valid. No active leases. Original global counters remain 16 Google / 10 GraphHopper / 2 requests.

| Scope | Existing ceiling | Proposed ceiling |
| --- | --- | --- |
| New `intent_contract` job | absent | 11 Google / 3 GraphHopper |
| Cumulative backend | 56 / 18 | 57 / 18 |
| Dormant phone | 12 / 3 | 12 / 3 |
| All acceptance including dormant phone | 68 / 21 | 69 / 21 |
| Historical non-acceptance consumption | 12 / 0 | unchanged |
| Effective historical total | 80 / 21 | 81 / 21 |
| Explicit allowance beyond original wave | 64 / 11 | 65 / 11 |

Actual historical consumption is 58/15 (46/15 acceptance plus 12/0 non-acceptance), including 42/5 beyond the original 16/10 wave. Full new backend consumption would be 57/18 acceptance or 69/18 historical, before any phone work. The old unused 10/3 slots are spent authorization, not retry permission. The new entire 11/3 job needs fresh approval even though the cumulative ceiling rises only 1 Google / 0 GraphHopper. Old phase caps remain enforced and finished results cannot be overwritten, resumed or recharged.

Stage limits share the hard 11-Google total: intent 1, initial research 2, itinerary 4, current-information 3, quality 2. GraphHopper shares 3 total: geocode 1 and route 2. Stage maxima are not additive entitlements. Two sequential named resolutions plus a quality-requested correction needs 12 Google and fails closed within 11. No automatic retries or alternate jobs.

## Exact future action sequence

1. Root reviews the frozen commit, SQL, activation, source manifest, tests and action-plan hashes. Obtain new explicit human approval for this entire additional job and cumulative ceiling change.
2. Refresh read-only DB, security, project, source and clock checks. Match all eleven saved rows, historical/result hashes, owner identity, current guard hashes, zero leases, protection, public flags and canonical deployment. Any mismatch stops.
3. Apply the exact frozen setup SQL once. It checks the old guard hashes, all eleven rows, consumed FAIL result and fixed grant; it changes constraints/guards without changing historical rows. Verify old rows and new guards immediately.
4. Apply the frozen activation once. It appends only `intent_contract`, bound to a new reviewed source/approval identity and the consumed `itinerary_metrics` parent. Read back its exact expiry and never renew or recalculate it.
5. The fixed grant remains **2026-10-14T14:07:20.536Z (16:07:20.536 Europe/Berlin)**. Activation gets at most nine minutes, capped by that grant. At least 270 seconds must remain at activation, worker startup, claim and first paid reservation: existing 240-second worker envelope plus 30-second result reserve. Queue/upload/build time must fit too. A late package is not executable; no deadline extension is proposed.
6. Exclusively create the dispatch marker, then invoke the frozen backend-only Vercel argv once with `--prod --skip-domain --no-wait --json`. The only substitution is the exact verified database expiry. Retain the marker on unknown CLI outcome and recover read-only; never redispatch.
7. Preserve one exact result/hash and paid trace, safe intent and itinerary diagnostics, measured route/source/current-information/quality/photo evidence and Wikimedia HEAD results. Verify every uploaded SHA1/mode and unchanged historical rows/counters. FAIL/unknown stops. Phone stays dormant pending actual backend PASS and separately coordinated matched endpoint/source review and activation.

Project protection remains `all_except_custom_domains`; public owner/supplement/followup flags remain false; canonical deployment remains `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2`. No domain change, native change, push or merge. Local fixture tests exercise phone guards only in disposable databases; they do not authorize phone execution.

## Focused offline verification

32 operator/intent diagnostic unit tests and 14 new-phase PostgreSQL tests pass, zero failures/skips. The PostgreSQL suite includes 37 composed worker scenarios with synthetic upstreams, including the three precise HTTP-200 intent-failure stages and successful route/quality/licensed-photo/HEAD flow. It checks 11/3 and cumulative 57/18, all-phase 69/21, fixed grant, old-row/result preservation, replay/identity rejection, concurrent claim/reservation rollback, 270-second start reserve, revoked sources, fake PASS rejection and newest-source phone binding. The spent `itinerary_metrics` phase cannot be reactivated, claimed or charged even with unused capacity.

All 474 JavaScript files pass syntax checking. Unchanged broad product regressions are covered by the separately reviewed product receipt and were not needlessly repeated. Private action evidence contains exact source, test logs, SQL/activation hashes, provider-free baseline/security/project observations and the executable argv template. Preparation made no external SQL mutation, deployment, paid provider request or phone activation.
