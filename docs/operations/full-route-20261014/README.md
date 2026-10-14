# Full route acceptance proposal — 2026-10-14

OFFLINE proposal awaiting Root review and a fresh direct human approval. Nothing in the source-transition diagnostic approval authorizes this route run. No SQL, activation, deployment, paid call or phone action during preparation.

## Outcome and retained product

One full run of the existing real `runReviewedRouteAcceptance` harness: remote intent, start geocoding, Search/Read, source-backed named places, real GraphHopper geometry, at most one existing route correction, current-information research, route quality, Wikimedia metadata/license and actual image HEAD proof. The fixed public approximately15km Ilsenburg loop request and hash `c73a3a6d32bfc825adc77726803a5a2217450857c0cc5d262ef68cb2898dafae` remain unchanged. The reviewed route-correction implementation and closed provider-error diagnostics remain byte-identical. No speculative URL repair or isolated control test.

PASS requires the same criteria: validated source envelope, accepted GraphHopper geometry and real statistics, accepted quality decision, remote intent, at least one matching licensed place photo with image HTTP200, and planner+photo completion strictly below120seconds. Conditions processing retains its existing checks. Wishes remain wishes unless verified; no safety promises. The worker maximum240seconds is not the native PASS deadline.

## Complete bounded call budget

| Stage | Google maximum | GraphHopper maximum |
|---|---:|---:|
| Remote intent |1|0|
| Start geocode |0|1|
| Initial Search + Read |2|0|
| Selection, named-resolution turns, first route and one correction turn |4|0|
| Geometry, first plus at most one correction |0|2|
| Current-information Search + Read + extraction |3|0|
| First and final quality review |2|0|
| Total |12|3|

These maxima fit together, not merely independently. The composed PostgreSQL fixture proves a12/3 success with two sequential source-backed named resolutions, first route, current-information research, quality-requested correction, second route, final quality and three image HEADs. The old11Google case stops before this complete sequence;12 is the smallest ceiling supporting the unchanged four-selection/two-quality contract. Arbitrary extra lookups or a second correction still stop. Wikimedia/Overpass/Wikidata accesses use the same bounded production pipeline; at most three final photo HEAD checks, no arbitrary redirect follow, no new paid provider category.

## Current consumption and proposed caps

Actual backend57Google/19GraphHopper; existing cap63/21 leaves6/2, which neither authorizes a new attempt nor covers the full12/3 sequence. Propose one new phase `full_route` with12/3, backend ceiling69/22 and including dormant phone81/25. Increase over existing caps: **+6Google/+1GraphHopper**. Phone allowance12/3 remains unused and locked. Earlier non-acceptance history12/0 remains intact: historical actual69/19, after a maximal new backend run81/22, combined historical ceiling93/25. Original global16/10/2 unchanged; additive ceiling77/15. No counters reset and no old slot repurposed as permission.

## Separate proposed time grant

The old absolute deadline remains **2026-10-14T14:07:20.536Z (16:07 Berlin)** on all fourteen existing rows, including the dormant phone row. Preparation, independent review, a direct human answer and safe full execution cannot be assumed to fit the remaining old window. Propose a separate new grant ONLY for `full_route`, ending **2026-10-14T16:00:00.000Z (18:00 Berlin)**. This is a proposal, not an extension already applied. No UPDATE to earlier grant rows. Approval after that proposed deadline requires a newly reviewed proposal, not silent movement.

After approval, one activation gives at most9minutes and never exceeds the new fixed grant. Claim and first paid reservation require270seconds remaining, preserving240seconds worker plus30seconds receipt reserve. Upload/queue/build delays that lose this reserve stop without calls. All exact expiry/source/input/approval/identity bindings remain enforced. There is no renewal or automatic redispatch.

## SQL and execution proposal

Use existing `route_acceptance`, no new table. Setup requires exact14-row digest `bb258a74c1ec715c3b5c94bc1ef62aea`, all old result hashes, old fixed grants,57/19, inactive phone, zero leases, unchanged security and exact prior guards. Add one12/3 phase, preserve old phase constraints and immutable results. New insert binds the exact finished diagnostic result `21d0687b3dc4e701f2e06f6fdcb8b63b56fa2ac030a9acef8437820de8133fb3`; this prerequisite is not route acceptance. Update only aggregate caps and operator claim membership. New grant/source/approval can be appended only once. Existing phone selection and activation remain unchanged and blocked by the previous route FAIL, even after a new full-route PASS. A later phone endpoint/source/deployment and time-grant review remains separate.

After Root and direct human approval: recheck all frozen hashes/old14rows/history/security/clock/Vercel state; apply frozen setup once; verify old rows/new guards; activate once; read exact expiry; create exclusive dispatch marker; invoke one frozen `--prod --skip-domain` deployment using the existing route-acceptance Vercel config and `approved_full_route_once`. No domain/protection change. Read-only source upload SHA1/mode comparison and immutable job/ledger reconciliation follow. Unknown dispatch or reservation stops, with read-only reconciliation and no retry. Original credentials stay in Vercel and are not inspected/exported.

## Remaining steps and honest limits

Offline passing tests do not prove a live route. The Search/Read diagnostic200 showed two grounding redirects can work; it did not repair or explain the earlier400. A repeated generic error remains unknown and stops this run. Required place access, geometry, distance, quality, timing or photo failure produces FAIL; no bypass, extra attempt or widened deadline. Root must review the concrete frozen package before the direct approval question. Full backend PASS must be independently verified before any separately authorized phone preparation; this package does not activate the phone.
