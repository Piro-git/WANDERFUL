# Waypoint correction and private diagnosis — full acceptance proposal

OFFLINE replacement proposal only. No execution is authorized. Diff base is expired, never executed package `86bda9676dd1d6c93e37556dfa51ebea32fefcad`. Its frozen plan, hashes and expired-stop receipt remain unchanged. Only the proposed deadline for the same unused `waypoint_audit` phase changes; this creates no second phase or additional run budget. Root reviewed product commits `1cc2d9356ad088034943c5851c37e1f9b69103cf` and `68e2327fb1eb922fd4e088f8e48c59b357017e14`. This package binds their unchanged combined product to one new `waypoint_audit` phase and `approved_waypoint_audit_once` flag. Root must review this action package, followed by one new direct human approval in the Backend chat. Earlier executed approvals are consumed; the approval for package `86bda967` was processed after its deadline and cannot authorize this replacement window.

## Complete test and unchanged acceptance

Exactly one existing full worker run uses the fixed approximately 15 km Ilsenburg loop request, input SHA256 `c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae`. Real Google intent and grounded Search/Read, GraphHopper geocoding and route geometry, at most one correction, current information, quality review, Wikimedia licenses and matching image HTTP 200 are required. The original request, required stops, source coordinates, 100 m approach gate, distance and backtracking checks remain unchanged. PASS also requires planner plus image checks strictly below 120000 ms. The 240 s worker abort is not a relaxation of that acceptance deadline.

| Stage | Google maximum | GraphHopper maximum |
| --- | ---: | ---: |
| Remote intent | 1 | 0 |
| Geocode | 0 | 1 |
| Initial Search/Read | 2 | 0 |
| Selection, resolution and correction model turns | 4 | 0 |
| Initial route and one correction | 0 | 2 |
| Current-information Search/Read/extraction | 3 | 0 |
| Initial and final quality review | 2 | 0 |
| Total | 12 | 3 |

At most three final image HEAD checks; bounded Overpass/Wikidata/Wikimedia code is unchanged. No automatic retry, second deployment or isolated diagnostic run. The real worker with synthetic HTTP and disposable PostgreSQL proves both the complete 12/3 budget case and persistence of new selected-stop references and negative waypoint measurements through finalResult. Required identities remain protected; diagnostics never enter public routes or model inputs.

## Accounting and preservation

Current backend actual: 69 Google / 25 GraphHopper. Current backend cap: 75/25. Proposed backend cap: 81/28, an increase of 6/3. Including the still dormant phone phase, the cap changes from 87/28 to 93/31. This same unused phase can reserve at most 12/3. Caps are identical to the expired proposal, with no additional budget on top of that proposal. Unused slots from previous phases are not permission to replay them.

The prior non-acceptance history is 12/0. Historical actual is therefore 81/25; maximum historical after this backend run is 93/28; historical combined ceiling including dormant phone is 105/31. Original global counters stay 16 Google / 10 GraphHopper / 2 requests. The additive ceiling changes from 83/18 to 89/21.

All 16 existing rows, exact result bytes/hashes, counters, bindings and grants remain unchanged. Setup requires count 16, the old 15-row digest `4bafb372bc0d09851568aabad2587234` and the exact `loop_feedback` row digest `3a2365ea768ce206f3829b257c43e716`. Together they bind all 16 rows. The last row digest was computed with local PostgreSQL JSONB from frozen final metadata and exact result bytes; a fresh live check is mandatory after approval. The consumed result SHA256 is `34c6b124f3399da589e2dbecb533a1da940f37b64155fef707e8ab31f8030289`, with FAIL and 6/3 consumption.

## Fixed time and one-shot execution contract

The proposed deadline for the unused waypoint-audit phase is 14 October 2026, 20:30 Berlin / 18:30 UTC. Full-route and loop-feedback grants retain 18:00 Berlin / 16:00 UTC; all older 14 grants, including phone, retain 14:07:20.536 UTC. New activation expires after at most 9 minutes and never after 18:30 UTC. Claim and first paid reservation require 270 s remaining, covering the 240 s worker plus 30 s receipt reserve. No renewal of an activated phase or change to any earlier grant. The new window requires Root action review and a new direct human approval before execution.

Before execution, verify current source hashes, all 16 prior rows/results/counters/grants, guard definitions, historical counters, key/security/zero leases, Vercel protection, disabled public flags, unchanged canonical alias and remaining time. Saved snapshots are dated. If preparation, Root review, direct approval, deployment and safe execution no longer fit, preserve the prepared package and stop.

The frozen sequence is one exact setup SQL, invariant readback, one exact activation SQL, exact expiry readback, then one exclusive dispatch marker and one Vercel deployment with `--prod --skip-domain --yes --no-wait --json` in the existing project. Five build environment bindings: phase, approval hash, backend tree, input hash and exact expiry. Only expiry is late-bound. No credential inspection/export, protection/public-flag/domain change or push. Unknown dispatch or reservation outcome permits only read-only reconciliation, never repetition.

After the run, compare every uploaded source SHA1 and mode to the frozen manifest, reconcile durable reservations and worker trace, recompute acceptance from exact immutable result bytes, preserve the result and have Root review it. No phone activation or native build is part of this package, even after PASS.

## Offline validation and limitations

The action plan records exact test logs, counts and hashes. Tests cover source/input/key/expiry identity, concurrent one-shot claim, reservation rollback and last-slot races, 12/3 phase and 81/28 backend caps, immutable result/history, prior/new revocation, missing time reserve, fake PASS rejection and dormant phone. The complete-worker fixtures preserve prior scenarios and exercise the new private fields in the stored result.

Historical geometry is still unavailable. The previous 112426 ms failed plan stopped before current information, quality and photos, leaving only 7574 ms within the 120000 ms acceptance window. No complete live latency success or historical root cause is claimed. New alternatives can still fail routing. A failure consumes the new one-shot approval and stops with evidence.
