# Complete route acceptance proposal — 2026-10-13

Status: source and offline validation only. No new migration, deployment, provider call, native activation or alias promotion is authorized by this document. The consumed GenerateContent approval does not cover this proposal. Root independently reviews this immutable source and the private action manifest before obtaining any required specific human approval.

The actual previous test ended with Google12 / GraphHopper0 / original requests2, HTTP200/STOP but missing valid positive query evidence. Its old nullable count does not establish zero searches. Historical rows/results stay byte-for-byte unchanged. The existing original Google16/GH10 guard remains unchanged. No retry of a consumed job, no reset and no expiry extension.

## Functional change

The selected GenerateContent product adapter now makes one Google Search-only call and one URL Context-only call. Positive valid query metadata and cited sources are required before reserving readback. The complete original user request, returned raw Content and opaque signatures are preserved. Final citations must independently identify the exact successfully read URLs; earlier citations cannot rescue an invalid final response. Actual provider attribution is carried through. No regional allowlist or default location is introduced.

Private diagnostics distinguish absent, empty, invalid_type, invalid_entries, over_limit and unavailable query metadata. These diagnostics contain no raw queries, pages, prompts or signatures. The old combined adapter remains for the immutable historical diagnostic source/tests, not selected product research.

## One finite two-phase allowance

| Phase | Google maximum | GraphHopper maximum | Admission |
| --- | ---: | ---: | --- |
| Complete operator acceptance | 12 | 4 = 1 geocode + up to 3 routes | One claimed job, at most 10 minutes |
| Dormant native acceptance | 12 | 3 routes; native resolves anchor | One intent plus one plan, at most 30 minutes after reviewed operator PASS |

Maximum new attempts24G/7GH. First4G fill the original counter from12 to16; at most20 further G are explicitly additive in the new private phase table. Original counters, cost limits and request2 remain intact. Operator-only maximum reaches actual total24G; both phases maximum actual total36G/GH7. Attempts reserve durably before outbound IO, including failed calls; no refunds. The overall grant expires within24 hours and cannot renew. Phone remains dormant until operator PASS, matching backend tree/key/approval, and a separately frozen Root-reviewed phone activation hash. No installation is part of this backend package.

Actual composed normal path: intent1 + initial search/read2 + model search_places1 + later model route_itinerary1 + current-information search/read2 + extraction1 when documents are readable + quality review1 =9G. At least6G are required even if current-information research is unavailable. Twelve allow bounded model revision and a second quality review. Planner generations11 exclude the initial intent1; routing attempts3 are enforced in the planner as well as the durable cap. No quality gate or disclosed place-ID gate is removed.

## Prepared action sequence

1. Read-only confirm canonical deployment/protection unchanged, original flags false, baseline12/0/requests2, consumed previous result, zero active leases, original wave guard MD5 d8b7ecca4776f5ae4346f9b16298da6d and current totals source MD5 a7c040b4e65dc3ff986515ec02bb94c9. Freeze all old rows/digests privately.
2. Root reviews source/tests and the private action manifest. Obtain concrete approval for the new SQL plus finite allowance; the previous human approval is exhausted.
3. Apply exactly routeAcceptanceSetup.sql once via the Supabase migration tool. This creates private RLS-protected route_acceptance and updates only the cumulative totals guard to include explicit new phase counters. Runtime cannot insert/delete/truncate/activate/change identity or grant deadlines; only operator-owned immutable transitions are allowed.
4. Immediately before execution, freeze a private approval record binding commit/backend tree, input SHA256, existing owner key/origin, grant deadline and operator deadline. Generate and review exact insertion SQL with routeAcceptanceActivationSQL. Two matching rows are inserted atomically: active operator and dormant phone. No credentials are included in the frozen record.
5. Export the committed backend to a new clean directory. Select vercel.route-acceptance.json explicitly with --local-config; ordinary vercel.json and project settings have no paid build hook. Set only WANDERFUL_ROUTE_ACCEPTANCE=approved_complete_route_once and the four public binding values WANDERFUL_ACCEPTANCE_APPROVAL_SHA256, BACKEND_TREE, INPUT_SHA256, EXPIRES_AT (all with WANDERFUL_ACCEPTANCE_ prefix). Existing cloud credentials are used in memory; never pull, print or rotate them. Deploy once to production target with --skip-domain, without promotion. Capture nested deployment.id/url and a dispatch marker before polling. Unknown dispatch outcomes require read-only recovery, not resubmission.
6. Worker claims once; calls real remote intent and geocoder, constructs schema3 from returned intent, then uses actual production planning dependencies, GraphHopper validation, quality review and geographically linked licensed Commons metadata. It fetches only bounded public HEAD for returned image URLs, with no credentials or redirects. Result includes source evidence, geometry/stats, licensed photo attribution, actual image response, stage counts and private diagnostics. Public logs contain only counters, boolean outcome and result hash. A failed acceptance sets build exit1 after persisting its result.
7. Privately read the completed result and independently inspect it. PASS requires routed/accepted GraphHopper geometry, positive source evidence, final quality review, remote intent, at least one linked licensed photo with HTTP200 image MIME and planning elapsed below120 seconds. HTTP200 alone is insufficient. Show source gaps/partial wishes honestly. Compare actual uploaded SHA1/modes with clean manifest and confirm canonical alias/protection/old flags unchanged. Persist immutable evidence and old-row equality proof.
8. Only after operator PASS, Root review and matching native app source may the dormant phone phase be activated with routeAcceptancePhoneActivationSQL, separately reviewed phone approval hash and <=30-minute deadline. Native requests retain actual session/lease/P256 admission. Activation/promotion/native install are not automatically performed by this package. Physical display/use remains an Integrator check; backend PASS is not physical-phone proof.

## Failure behavior and limits

Missing search evidence stops before read; invalid final citations stop before route planning. Insufficient data, unmatched routes, absent licensed photos, timeout, failed quality, failed image HEAD or changed provider schema produce FAIL, consume actual attempted quota and leave phone dormant. Do not replace missing photos, infer route quality or fake model/tool history. No paid retries beyond the finite job. Routes remain planning aids and requested wishes remain unverified unless evidence supports them.

Media is still the product's optional bounded lookup, currently a two-second aggregate metadata window. The stricter acceptance deliberately fails if no valid image completes; it does not silently extend product latency or substitute imagery. Successful fixture tests are not live-provider evidence.

## Local verification

Run Node22 syntax checks and targeted tests for staged research, old protocol compatibility, diagnostics, native composition, acceptance evidence, planner, routing, quality, media and budget policy. Run src/ownerAccess/runRouteAcceptancePostgresTests.js in a credential-cleared environment using local PostgreSQL17 only. The PG suite reconstructs spent historical phases via their real guards, then checks new migration, competing claims, monotonic caps, unpaired charges, immutable/hash-verified results, native gating/leases/replay, revoked keys and a full real-composition synthetic HTTP acceptance (9G/2GH/3 image responses). The temporary cluster is removed. All fixtures are synthetic and never call live providers.
