# Hiking phase 8 — regional OSM junction data

Branch `codex/hiking-routing-phase8`, local work, draft for review. Started at verified main `4cabc8b` and fast-forwarded to the required Phase 7 draft `e0d644a`. Review the delta against Phase 7. No changes to Swift, production, storage, databases, workflows or credentials.

## Completed

- Added an offline PBF builder and a versioned archive reader for local directories or static HTTPS byte ranges. See [operator instructions](../../scripts/osm-junctions/README.md).
- Interactive hiking loops try a regional lookup before the Phase 7 snapshot and Overpass. An unusable pair can fall back. Isolated selected stops can receive additional hints when the earlier lookup supplied none. The stop identity, unknown access state and route acceptance checks remain intact.
- Old or invalid snapshots, bad checksums, broken range responses, missing coverage and decompression limits fail closed for the archive. A warm instance can reuse fresh cached tiles during an outage.

## Verification on 2026-12-17

- Node 22 on branch and main with locked install, build, full backend tests, 10/10 route acceptance and research configuration checks. Branch passed 2,608 including 11 new archive tests. Main passed 2,588. Each skipped 18 and failed only the known committed-range whitespace test in `stagingPhase1V2DiffCheckEvidence.test.js`. Task diff clean.
- Three Python builder tests passed. A temporary merge of drafts 1–8 built and passed 563/563 selected routing, research, multiday, stays, guide, fallback and wish tests.
- Two small public OSM extracts were converted to PBF with their HTTP response dates as trial timestamps. Production inputs must have source timestamps. Data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Ten tiles produced 59,750 bytes plus a 970-byte index. The local HTTP range test fetched 28,771 and 24,727 bytes respectively, then reused cached chunks with the server stopped. No external storage or hosted TLS origin was tested.
- With Overpass unavailable, fixed structured intent, simulated review and a real local GraphHopper 10.2 foot graph, both branch and combined backend reproduced the Phase 7 five-kilometre trials. Am Tiergarten used 224 eligible forks and selected a 4.685 km loop with 0% repeated geometry. Schierke used 131 and selected 5.438 km with 8.9% repeated geometry. The new builder excludes some forks conservatively. These local trials do not establish trail safety, live service quality or coverage elsewhere.

## Remaining

A local two-area test archive was left outside Git in the original workspace output directory. It expires after seven days. No hosted provider calls with keys, live Gemini or openrouteservice tests, device tests or iOS builds in this backend-only delta. Before rollout, benchmark full regional extracts, provision a trusted serving location and ongoing refresh, check actual storage and transfer costs, then verify the hosted path in staging. Forest estimates, place search and the routing graph remain separate sources.
