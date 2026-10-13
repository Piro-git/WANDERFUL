# URL-only research contract and bounded media repair

Offline candidate following actual e8bc862 FAIL (result SHA256 0a91594efdbd171c8a13140ceb6e5e4bf4ef7e3912ff0107b5e07f613e285906). The live read was HTTP200/STOP with2 successful reads and no accepted source/support arrays. The validation boundary is known; missing raw response prevents claiming the exact missing field or provider-side cause. No new provider call, deployment, migration or activation was performed for this repair.

## Provider contract, checked2026-10-13

The official GenerateContent REST reference defines URL retrieval status and URL separately from GroundingMetadata/chunks/supports: https://ai.google.dev/api/generate-content#UrlContextMetadata and https://ai.google.dev/api/generate-content#GroundingMetadata. A successful URL retrieval is not a sentence citation. The current https://ai.google.dev/gemini-api/docs/url-context guide uses Interactions steps/annotations; those fields are not transplanted into GenerateContent.

## Implemented evidence path

Both grounded and URL-only readback paths first validate the exact requested source selection and every attempted URL/status, including failed attempts and duplicates. Genuine final grounding retains its existing strict parser. Without it, the adapter re-parses the actual initial search response and discards all newly generated readback prose. Original blocks survive only when all their cited URLs were read. Otherwise only genuine original passage spans with all cited URLs read and no overlapping unread attribution may be excerpted. Exact source text is sliced at validated scalar boundaries and existing offsets are translated to UTF16-relative positions. Source-level references are never upgraded to passage citations or silently narrowed. No remaining evidence is FAIL.

The explicit new provenance is `answerStage=initial_search_with_verified_reads`, `queryStage=initial_search`, `readbackUsed=true`. It does not claim a final readback answer. Original search queries, attribution HTML and source count remain; valid optional repeated attribution is also retained. Every retained citation must have an exact successful read. Unknown source facts and route access remain unknown. `reconcileRouteEvidence` continues to require independent place identity/document evidence; the test confirms unconfirmed claims remain unconfirmed.

Read-only inspection of `TrailMind/Services/DynamicWebResearch.swift` confirms provenance is not decoded there; retained blocks, scopes, counts and UTF16 offsets fit its existing validators. No native source/build/install was changed. Native decoding/UI of the eventual actual route remains an Integrator acceptance task.

## Media reliability

A verified direct OSM→Commons file link now avoids an unnecessary Wikidata request. Exact filename, mapped-place identity, license, author, MIME and permitted image host checks remain. Optional media gets at most10seconds rather than2seconds for existing5second requests, still capped by the remaining planner/caller deadline. Two workers, at most3enrichments/3photos, cancellation and honest missing photos remain. Only rate limiting stops the whole optional media circuit; a per-place timeout/unavailability no longer suppresses later independent stops. No automatic request retry or invented replacement image.

Simulated-clock tests exercise a licensed real Wikidata→Commons adapter chain taking3seconds, three-place two-worker timing, the10second ceiling, caller cancellation, late responses, per-place timeout and rate limiting. Media can still be absent because links/licenses are missing or latency exceeds the cap. The prior live run never reached Wikimedia, so this is a reliability repair, not a claimed diagnosis of an observed Wikimedia outage.

## Verification

367 relevant fixtures passed,0failed; one guarded historical GenerateContent PostgreSQL test is skipped in this fixture-only command. The separate temporary PostgreSQL completion suite passed10tests,0failed/0skipped, exercising22 complete-worker scenarios with synthetic HTTP. Four new scenarios reproduce URL-only STOP/two reads/no grounding through the actual worker: complete route/photos PASS, one-photo PASS with2honest gaps, no successful reads FAIL, dangling annotations FAIL. New successful paths use9Google/2GraphHopper. Existing named-lookup complete path uses10/2. SQL history, spent-job replay and native budget guards are retained in that suite. JavaScript syntax checker covers442files.

No live PASS, physical-phone readiness, unrestricted geographic coverage or native rendering is claimed. No budget, SQL, authentication or existing execution identity is changed in this functional repair. A separate concrete once-only execution proposal must be reviewed and explicitly authorized before any paid run; spent e8bc862 cannot be reopened. The inherited deadline remains2026-10-14T14:07:20.536Z.
