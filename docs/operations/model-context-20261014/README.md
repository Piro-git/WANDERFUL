# One model-context and circuit-correction acceptance experiment

OFFLINE PROPOSAL ONLY. Root approved the product changes in `84163007e7ad09ab1c29c58989013d4fa10030ce` and `8711d29c0d625c6380bd5d208c9ebe3739567895`. This action package adds one separate `model_context` phase and `approved_model_context_once` worker flag. Root must review the immutable action package before a new direct human approval. The previous `waypoint_audit` one-shot was executed and consumed; neither its approval nor its remaining time authorizes this experiment.

## Purpose and full acceptance

Test whether the combination of sourced circuit correction and substantially smaller model access context produces an acceptable complete route within the unchanged 120-second threshold. The 23-POI synthetic production fixture reduced selection/correction/quality request sizes by approximately 66–72%; that is not measured live latency. The previous live plan took 136,482 ms and failed excessive backtracking before final conditions, quality and media.

Exactly one existing full worker run uses the fixed approximately 15 km Ilsenburg request, SHA256 `c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae`. It includes real remote intent, grounded Google Search/Read, GraphHopper geocoding/geometry, at most one route correction, current information, final quality review, licensed Wikimedia metadata and matching image HEAD checks. Required stops, original source coordinates, 100 m approach, distance/backtracking validation and full backend evidence remain unchanged. PASS requires all existing gates, including planner plus image checks strictly below 120,000 ms. The 240-second worker abort does not relax acceptance or the native timeout.

| Stage | Google maximum | GraphHopper maximum |
| --- | ---: | ---: |
| Intent | 1 | 0 |
| Geocode | 0 | 1 |
| Initial Search/Read | 2 | 0 |
| Selection/resolution/correction | 4 | 0 |
| Initial route and one correction | 0 | 2 |
| Current-information Search/Read/extraction | 3 | 0 |
| Initial and final quality review | 2 | 0 |
| Total | 12 | 3 |

At most three final image HEAD checks. Existing bounded Overpass/Wikidata/Wikimedia behavior remains unchanged. No automatic retry, second deployment, isolated diagnostic attempt or iPhone activation is included.

## Exact accounting and history

Read-only DB evidence at 2026-10-14 16:57:37 UTC confirms 17 rows, backend usage 76 Google / 28 GraphHopper, zero active leases, valid stored result bytes and dormant phone at 0/0. Proposed backend cap changes 81/28 → 88/31 (+7/+3), allowing at most the new 12/3. Including the dormant phone allowance, the cap changes 93/31 → 100/34. Five unused older Google slots are not permission to repeat any consumed phase.

Non-acceptance history remains 12/0. Historical actual is 88/28; maximum historical after this backend experiment is 100/31; historical ceiling including dormant phone is 112/34. Global counters remain 16 Google / 10 GraphHopper / 2 requests. The explicit additive ceiling changes 89/21 → 96/24.

All 17 prior rows, counters, result bytes/hashes, source/approval bindings and grants remain unchanged. Setup binds count 17, the prior 16-row digest `ed9dffaad11aebaf5cc5b7a895ad4c1f`, and waypoint-audit row digest `aea5760d539b85be0c4a81c083510e03`. The independent complete 17-row digest is `2a87a456b00363a38756cdd443bfd7ed`. Latest result SHA256 is `9f2a56cdfee0fa6d4cb3c1e9631b3167726da3bdda3c5b1abe6efaa9f21bf70f`, FAIL with 7/3 consumption.

## Proposed time and exact execution sequence

New phase deadline: **14 October 2026, 22:00 Berlin / 20:00 UTC**. This is a new proposal requiring new approval. Previous waypoint-audit grant remains 18:30 UTC; full-route and loop-feedback remain 16:00 UTC; all older 14 grants, including phone, remain 14:07:20.536 UTC. None is renewed.

Activation expires at the earlier of nine minutes after activation and the new fixed deadline. Claim and first paid reservation require at least 270 seconds remaining, covering the 240-second worker abort and 30-second receipt reserve. If review, approval, deployment and safe execution no longer fit, stop without extending the package.

After Root action review and new direct human approval: verify fresh source/history/security/project/time invariants; apply the exact frozen setup SQL once; verify all old records and guard hashes; apply exact frozen activation SQL once; read exact expiry; exclusively create the new dispatch marker; invoke exactly one Vercel deployment with `--prod --skip-domain --yes --no-wait --json` in the existing project. The phase, approval SHA, backend tree and input SHA are fixed build bindings. Only the activation expiry is late-bound from readback. The existing production environment supplies the isolated worker; canonical domains are not reassigned. No push, credentials export, protection/public-flag change or native build.

The stage contains only tracked source from the immutable commit plus non-secret project linkage, with per-file Git blob, SHA256, upload SHA1 and mode. Preserve the exclusive dispatch marker even on unknown CLI outcomes. Unknown dispatch or reservation means read-only reconciliation, never retry. After the run, compare every uploaded source hash/mode, reconcile durable usage against trace, recompute acceptance from immutable result bytes and submit the actual receipt to Root. A failed experiment consumes this approval and stops.

## Local validation

Action-plan evidence records the exact unit, syntax and disposable PostgreSQL results. Tests exercise the new phase plus prior scenarios: source/input/key/expiry mismatch, concurrent claim, rollback and final-slot races, 12/3 and cumulative 88/31 caps, fake-PASS rejection, immutable history, revocation, insufficient time, duplicate setup/activation/claim and dormant phone. Eight new full-worker scenarios use synthetic HTTP, including complete 12/3 quality correction, required-stop failure, provider failure and missing-photo rejection. These tests do not establish live route quality or latency.
