# One bounded route correction — offline action proposal

This package follows the reviewed diagnostic commit `753ef4bfdfd0e4af4d9eb7f463c9d94da04e59a6`. It prepares one future backend job; preparation does not apply SQL, activate a budget, deploy, call a provider, alter an iPhone installation or push Git. Root must review the exact committed package and obtain a new specific human approval before any live mutation. The prior four failed jobs remain immutable; their exact last geometric rejection is still unknown.

## Proposed action and budget

Apply exactly `routeRevisionSetup.sql` once in existing Supabase project `mbvzwsrtqcrwhvykugcd`. Append one `revision` phase through `routeAcceptanceRevisionSQL` with a fresh approval hash, reviewed backend tree, fixed input and inherited grant. Deploy that exact backend once in existing Vercel project `prj_s58Xlu24J4AkuvUIjDaX5Uc454R7`, team `team_nvtnn3IzOLpftJqVS6hMkqCh`, using `--prod --skip-domain`, `backend/vercel.route-acceptance.json` and `WANDERFUL_ROUTE_ACCEPTANCE=approved_revision_once`. Keep public owner activation flags false. No canonical alias, project build-hook, domain, role, credential, RLS or privilege change is included.

| Ledger / limit | Existing | Proposed |
| --- | ---: | ---: |
| Actually consumed backend acceptance | 18 Google / 5 GraphHopper | unchanged |
| New one-shot backend job | absent | at most 12 / 3 |
| Cumulative backend acceptance ceiling | 22 / 5 | 30 / 8 (+8 / +3) |
| Separate dormant phone allowance | 12 / 3 | 12 / 3, still gated |
| All acceptance phases ceiling | 34 / 8 | 42 / 11 |
| Earlier non-acceptance consumption | 12 Google / 0 GraphHopper | unchanged |
| Full historical + acceptance ceiling | 46 / 8 | 54 / 11 |
| Original global wave guards | 16 Google / 10 GraphHopper, requests 2 | unchanged |
| Explicit additive maximum | 30 Google / 0 GraphHopper | 38 Google / 1 GraphHopper |

Preserving the original global guard does **not** mean preserving the effective total budget: this proposal explicitly raises the effective cumulative ceiling. All 12/3 of the new job requires approval. The four arithmetically unused Google calls do not authorize replay, and phone allowance never funds backend work.

Before setup the original global counters must be exactly 16 Google / 5 GraphHopper / 2 requests. The five GraphHopper calls are prior acceptance calls. SQL additionally proves **zero non-acceptance GraphHopper consumption**, so `originalGH = LEAST(totalAcceptanceGH, 10)` is valid. Each reservation locks the common transaction advisory lock before reading counters or locking its row; one atomic increment consumes one allowance. For acceptance GH1–10 the original global GH counter also increments. Acceptance GH11 is exactly one explicitly additive ledger charge, leaving the original global counter at10. GH12 is rejected. No original guard is edited; SQL aggregate checks independently cap additive work, all acceptance, backend and phone. Rollback undoes the whole reservation; upstream failures after committed reservations never refund it.

## Complete offline correction proof

The composed worker uses the actual intent, research, planner, GraphHopper geometry validator, quality reviewer, Commons metadata/license adapter and image reachability code against synthetic HTTP and an isolated local PostgreSQL database. The first selected itinerary yields a real fixture geometry of 6,556.776m, rejected against the 15km target. The next model turn receives `soft_distance_deviation`, that measured distance and one remaining attempt. It selects three different discovered IDs; the next GraphHopper request uses different waypoints and returns a distinct validated 14,424.907m geometry. Quality review and three licensed linked Commons photos with image HEAD200 complete the acceptance.

That synthetic correction succeeds with **10 Google / 3 GraphHopper**, two route calculations, three itinerary turns, one quality review and three photo HEADs, below the unchanged native 120s acceptance deadline. A companion test supplies an invalid second geometry and remains FAIL at6/3 with no quality or media work. This validates control flow and accounting, not real provider latency, outdoor claims or live success. Additional model turns, unavailable sources, quality rejection and the existing deadline can still produce FAIL. No tolerance or safety check was changed.

The worker maps the cap to 11 planner generations and two route attempts: one geocode plus at most two routes. Current-information generations remain3, enrichment/photo caps3 and media timing unchanged. Two distinct routes permit at most one correction; duplicate itinerary protection remains. No failed or ambiguous dispatch may be repeated.

## Exact SQL and preflight

No new table, column, role, policy, trigger or privilege. SQL extends the existing phase CHECK, adds the 12/3/10minute revision CHECK and replaces the same two invoker guard bodies. Old12/4,19/4 and22/5 bounds remain attached to their exact historical phase sets; the new backend30/8 and overall42/11 checks are explicit.

Required old function MD5s: write `3a782d560167881d39e39eb1b8550a74`, totals `62de519b9f99761b28affbaebdb2130b`, original wave definition `d8b7ecca4776f5ae4346f9b16298da6d`. Setup requires exactly five acceptance rows, four finished FAILs at2/1,7/1,3/1,6/2 with the pinned result hashes and hash-valid payload bytes, plus untouched dormant phone0/0. It checks fixed grant, zero non-acceptance GH, global counters and no active leases. Applying twice fails. A new phase cannot reuse any old source/approval or alter key, origin, input or grant; old results cannot be reset, edited or refunded.

Use `preflight.sql` only for a future fresh read-only check. Compare all five phase metadata records with the saved actual source-read final DB evidence linked by the action bundle; verify result bytes against the four pinned hashes. Freeze the fresh five-whole-row and four-history-table digests before mutation, then compare after setup, activation and completion. Do not confuse the prior receipt's `oldRowsDigest` (four rows excluding source_read) with this new `oldFiveRowsDigest` (all five). The digest formulas are explicit in the new query.

Inherited grant deadline is exactly **2026-10-14T14:07:20.536Z**, **14 October 2026 16:07:20.536 Europe/Berlin**. Setup now explicitly matches that timestamp on every old acceptance row. Activation inherits it and cannot renew it. Following human approval, freeze the approval hash and an approximately nine-minute execution expiry wholly inside that deadline; generate, inspect and hash exact activation SQL before applying once. If the grant has expired, stop and present the separately needed action. Do not silently replace this grant or window.

Before dispatch also verify clean exact commit/tree/source hashes, existing project root `backend`, deployment protection `all_except_custom_domains`, unchanged canonical deployment `dpl_4x2pEJ1L6d7KfqZK2APHmcgWv6g2` and owner flags false. An unknown dispatch outcome requires read-only recovery of deployment/job identity, never retry. Preserve exact upload SHA1/modes, result bytes/hash, provider trace, geometry/stats, quality, license/identity/imageHTTP proof, elapsed times and final counter/history digests. FAIL ends the job even if allowance remains.

## Phone remains conditional

No phone activation belongs to this backend action. Original phone grant columns stay unchanged; effective source is the new revision first. Native activation requires actual revision PASS, a separate bound Root-reviewed phone approval and the same fixed grant. Old source credentials fail. The original phone12/3 is never increased, borrowed or refreshed. Serving the tested backend at the intended iPhone endpoint and the Integrator's native acceptance remain separately coordinated work; this package does not change the domain.

## Verification and documentation

Run Node22 fixture tests: `node --test test/routeAcceptance.test.js test/routeFailureDiagnostics.test.js`; then `node src/ownerAccess/runRouteRevisionPostgresTests.js` with PostgreSQL17 binaries on PATH. The local runner initializes a disposable localhost-only database, not Supabase. New DB coverage includes all old rows/history preservation, production-digest rejection, exact fixed grant and zero non-acceptance GH preconditions, activation/replay, source binding, cap exhaustion, missing original charges, rollback, concurrent last-slot reservations, phone PASS gates/lease linkage, revocation and complete production-worker composition. Run the prior source-read PG suite as a regression and the JavaScript syntax checker. The private immutable action bundle pins all test receipts and source hashes.

Provider-independent SQL semantics were checked against [Supabase database functions](https://supabase.com/docs/guides/database/functions) and [PostgreSQL17 constraint triggers](https://www.postgresql.org/docs/17/sql-createtrigger.html); the public Supabase changelog Markdown endpoint was unavailable through the web reader. No new Supabase platform API or library is introduced.
