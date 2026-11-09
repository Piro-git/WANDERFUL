# Search-to-read operator proposal — 2026-10-14

Offline proposal only. Root reviews the frozen bundle before a new direct human approval in the Backend chat. The spent 2e7785e approval does not authorize this action. Do not apply, activate, deploy or call providers during preparation.

## Purpose and smallest live scope

Use the reviewed diagnostic product 0edc640 with the actual production Search and Read builders and one fixed public Ilsenburg request. First-request SHA256: `91c07096f6ada7fc498921f36683a6616d8cc2ef78350f8f0011e6a4b39e415c`. Exactly one Search is attempted after a durable claim/reservation. At most one Read follows a validated Search. Maximum 2 Google / 0 GraphHopper. No intent, routing, geocoding, quality, conditions, Wikimedia requests, phone calls or retry. Existing product requests and transport remain unchanged.

## Durable execution and preserved history

Reuse `route_acceptance`; no new table. Setup adds phase `source_transition` and a constraint for 2/0, zero intent/plan admissions, fixed input and `acceptance_pass IS DISTINCT FROM true`. Only the insert and claim branches of the existing write guard change. All thirteen existing rows must match digest `6243e07164100a708a3594b46fc771a0`. Exact prior FAIL result: `1b38caa4b258edc088a9fc7e31d749bb2fe74badb699c930dbd7759ad91ff09f` at 3/1. Old results/counters, public privileges, cumulative guard and route-only phone selector remain unchanged.

Fresh approval hash, backend Git tree, input hash, key identity, origin and exact read-back expiry bind the one job. Activation is postgres-only, at most nine minutes and never beyond **2026-10-14T14:07:20.536Z**. Claim and first call need at least 150 seconds; the worker allows 120 seconds including setup/research and keeps 30 seconds for receipt. Production adapter timeouts stay 60 seconds per stage. No activation renewal or redispatch after an unknown result. An ambiguous reservation stops before dispatch and is reconciled by reading the durable ledger under the existing lock. A confirmed reserved-but-undispatched call remains charged. If reconciliation cannot be confirmed, stop for read-only operator recovery.

Diagnostic `verified` means only that both research envelopes/citations were validated. Persist the result with `routeAcceptance:false` and `acceptance_pass=false` even for diagnostic success. JavaScript and the SQL constraint reject a route PASS; phone activation still requires the last real route result, which remains FAIL. This test cannot validate GraphHopper routes or Wikimedia images.

## Budgets — no increase

Backend actual 55/19 → at most 57/19. Existing backend cap remains 63/21, including dormant phone 75/24; phone remains unused 0/0. Earlier non-acceptance history 12/0 means historical actual 67/19 → at most 69/19. Original global counters remain 16/10/2. Remaining slots are not retry permission.

## Concrete action after review and direct approval

1. Verify frozen commit, source manifest, SQL/activation hashes, expiry, exact thirteen rows, old history digest, guard/security metadata, zero leases, Vercel project/protection/three disabled public flags and unchanged canonical deployment.
2. Apply the frozen setup exactly once; verify old rows and new write guard (`ccb263b21cd87cd1ee8fba915a72377c`), unchanged totals (`a333b477c4ae61a1ddd26667f6878e39`).
3. Apply frozen activation once. Bind its exact millisecond expiry from readback, requiring at least 150 seconds before the paid start; never recalculate or renew it.
4. Exclusively create the dispatch marker and invoke the frozen Vercel deployment command once, `--prod --skip-domain`, using `vercel.source-transition.json`. No domain or protection change. Only the expiry is a late-bound argument. Production credentials are consumed in Vercel; never export or inspect them.
5. Read deployment inventory/status, upload SHA1/modes and immutable result. Preserve final counters, source hashes and all prior receipts. Unknown dispatch never permits resending.

## Decision after result

Field/schema/tool/URL wording yields a bounded provider hint, not a proven cause. A literal URL match is only lexical evidence. Generic/unclassified error remains unknown. Success proves the source transition for this fixed sample only; it neither proves the old intermittent 400 is repaired nor releases a full route or phone run. See `docs/development/SOURCE_READ_DIAGNOSTIC_2026-10-14.md` for the detailed decision tree and privacy limits.

## Verification

The existing disposable PostgreSQL fixture retains historical phases; a small added helper exercises exact migration, activation replay, concurrent claim, source/input/expiry binding, 2/0, reservation rollback/races, expiry/revocation, immutable result and phone blocking. Six composed harness cases cover verified research, Search/Read rejection, unknown committed/rolled-back reservation and cancellation after reservation. Test fixture substitutions affect synthetic hashes and time only; unmodified production SQL must reject the fixture first. Unit tests cover inactive worker, configuration/absolute-deadline rejection and existing privacy/timeout behavior. Native and production route builders remain unchanged.
