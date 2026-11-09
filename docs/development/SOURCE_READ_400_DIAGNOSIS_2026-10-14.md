# Source-read HTTP 400: offline diagnosis and candidate

The actual rejection cause is **unknown**. This change fixes a demonstrated request-validation gap and isolates the source-read request using a documented single-turn URL Context pattern. It is a reviewable candidate, not evidence that the historical 400 or complete live route flow is fixed.

## Observed facts

The approved `stage_budget` job on source `6cc8c67589141486df8ea481839a0ffd6693614a` stopped with remote intent 200, GraphHopper geocode 200, Google search 200 and Google source-read 400. It used 3 Google / 1 GH; no selection, route calculation, CurrentInformation, quality or Wikimedia ran. Plan time was 32286 ms, whole job 54088 ms. Result SHA256 is `caf839e584fd5201323e78b9f0f1e1aedc421318759c08fdb33ae2a5025ff96e`; actual receipt SHA256 is `cab9d804f5f05266773df7d66a6dea05d9877217df3f90ed02de532c8855ee85`.

Saved search metadata: STOP, one reported query, three grounding sources, five supports, zero reads/client function calls, 4546 attribution bytes, 2413 tokens. Those counts cannot identify the exact source URLs, returned Content/Part fields, signature validity, server-side hidden state or provider rejection message. The old HTTP boundary discarded all bounded error bodies. No secret-bearing logs or keys were inspected to fill that gap.

The preceding `selection` receipt on `d7c176b` records source-read HTTP 200. Therefore URL-only research is not universally unsupported in this deployment. It does not prove the rejected request was valid.

## Protocol evidence, checked 2026-10-14 Berlin

* Google's GenerateContent URL Context guide explicitly lists `gemini-3.8-flash` and demonstrates a new request containing user text and source URLs with only `urlContext`. Limits include 20 URLs and 34 MB per retrieved URL, public access, and unsupported paywalled/YouTube/Workspace/audio/video content. Our existing three-URL cap remains. API/tool compatibility is supported; accessibility and retrieval of the missing historical URLs remain unknown. [URL Context](https://ai.google.dev/gemini-api/docs/generate-content/url-context)
* `Content` carries role and ordered parts. Roles are user/model; Part data is a union. Single-turn requests have one Content. The old application validator checked total bounds but accepted invalid roles, unknown Content/Part keys and client-function parts in its purported text-only research boundary. [GenerateContent API](https://ai.google.dev/api/generate-content#Content)
* For actual continuation, Google advises returning signatures in their original parts. Function-call signature omissions can cause 400; text-only signatures are not strictly validated according to that guide. Old code retained the complete model Content and signatures; missing signatures are therefore **not demonstrated** here. Fresh reads deliberately start an independent task with the same original request rather than editing or partly replaying a signed model turn. [Thought signatures](https://ai.google.dev/gemini-api/docs/generate-content/thought-signatures)
* Explicit server-side tool-context circulation uses `includeServerSideToolInvocations`, preserves all returned tool parts/IDs/signatures and requires VALIDATED when enabled. Our search/read calls do not enable this feature or mix custom function declarations. The docs do not prove that the old switch from search-only to URL-only tools was intrinsically invalid. [Tool combination](https://ai.google.dev/gemini-api/docs/generate-content/tool-combination)
* Google Search metadata examples contain `vertexaisearch.cloud.google.com` citation URIs. Such a URI is not proof of the destination publisher URL. The candidate keeps the exact validated URI, does not derive a URL from title/text, resolve redirects, fetch extra pages, or manufacture a source mapping. A mismatching returned URL still fails the evidence check. Whether a particular grounding redirect can be read by URL Context is a live unknown. [Grounding metadata](https://ai.google.dev/gemini-api/docs/generate-content/google-search)
* Google RPC errors may carry status, message and typed details such as ErrorInfo. We preserve only finite classifications, never the arbitrary strings. [Google API errors](https://google.aip.dev/193)

## Findings versus hypotheses

| Item | Evidence and conclusion |
| --- | --- |
| Request validator accepts invalid shape | Reproduced offline on exact pre-fix source: invalid role, unknown Content key, unknown Part key and non-text function part all accepted. Fixed with a strict application-owned single-user/text schema. This is not proof any occurred in the real request. |
| Search model state copied to another tool stage | Direct code fact: old read body was `[original user, entire search model Content, URL-read user]`, with a changed tool/system policy. The candidate needs no model state for the independent read. Unknown model keys and signatures can no longer enter that outbound body. |
| Signature/tool-state rejection | Plausible request-dependent explanation only. The old code preserved signatures and no missing-signature evidence was retained. No claim that all continuation requests are invalid. |
| Grounding redirect/access/content restriction | Plausible only. Exact historical URLs are unavailable; no redirect resolution or speculative URL substitution added. |
| Model/tool globally unsupported | Contradicted by current documented support and historical source-read 200. Request/account-specific restrictions still cannot be ruled out. |
| Error diagnostics opaque | Demonstrated: HTTP400 became `provider_rejected` with no bounded structured reason. New opt-in Google diagnostics resolve this observability gap where recognized metadata exists; unfamiliar or malformed errors remain explicitly unclassified. |

## Candidate behavior

Search remains one search-only generation. Only fully validated search evidence authorizes the existing separately reserved URL-read generation. Its new body has one user Content with two text parts: the **unchanged** `buildWebResearchInput(request)` string, then the fixed read instruction and exact deduplicated first three cited URLs. No search-model prose, opaque signatures, tool state or unrelated URLs are replayed. This is an independent request; there is no continuation token or fabricated conversation state.

The genuine search response, grounding spans and required attribution remain local. The unchanged evidence parser requires actual successful retrieval of the requested identities and rejects dangling citations or unrequested URLs. URL-only output without final grounding may retain only the original grounded passages whose exact sources were successfully read; uncited readback prose never becomes evidence. User intent, natural-language preferences, real source research and downstream verified GraphHopper/Wikimedia flow remain intact. No mapped-only fallback or synthetic success.

The legacy combined-tool research adapter is unchanged. The active staged adapter and its CurrentInformation reuse receive the fresh read behavior. Planner call budgets, selection/correction counts, timeouts, worker, SQL, activation logic and all spent phases are unchanged.

## Bounded rejection diagnostics

Only the staged Google HTTP adapter opts into `errorDiagnostics: google_rpc`. It reads at most the existing 8192 error-body bytes under the existing deadline, then discards them. It attaches only a frozen allowlisted projection to the adapter error; both private logging boundaries re-filter it. Existing normalization for 400/401/403/429/5xx and public API messages stays unchanged.

Fields: HTTP status (400–599), closed RPC status, body state (`json`, `non_json`, `invalid_json`, `invalid_shape`, `too_large`, `unreadable`), a closed message-pattern hint, selected closed ErrorInfo reason, and numeric field/detail masks. Message hints (`missing_thought_signature`, `invalid_thought_signature`, `unsupported_tool`, `invalid_url`, `invalid_payload`, `unclassified`) are wording classifications, not root-cause assertions. Unknown provider strings become `UNRECOGNIZED`/`unclassified`.

BadRequest field mask: contents=1, tools=2, system instruction=4, generation config=8, other=16. Detail mask: BadRequest=1, ErrorInfo=2, other=4. At most 16 details and 16 violations per detail are inspected; field names are never retained. No body, error text, description, metadata, URL/query, key, prompt, coordinate, signature or arbitrary reason escapes in errors, private logs or public responses. Oversized streams are cancelled. Cancellation/deadline wins; maximumAttempts remains exactly one.

## Verification and boundary

* Before-fix reproduction: four invalid request constructions accepted on `6cc8c675`; all now rejected.
* 72 focused tests pass: strict shape, preserved original prompt, fresh-context independence, exact redirect identity, no guessed URLs, no calls after denied reservation/cancellation, structured/malformed/oversized error handling, opt-out behavior, deadlines, enum forgery and redaction at both log boundaries.
* 405 focused regression tests pass (includes the above relevant suites): research, citation/read evidence, source documents, conditions, routing, quality, media, adapters, endpoint, allowance and shared stage budget. No failures/skips.
* 14 local PostgreSQL tests pass, including 34 complete-worker scenarios. New synthetic read400 case persists 3/1 usage, closed INVALID_ARGUMENT/contents diagnostics and generic public research_unavailable; no route/media, replay or extra call. Its synthetic error body is an observability fixture, **not a reconstruction** of the actual discarded error. Existing full 11/3 success and quality-cap refusal scenarios still pass.
* JavaScript build checks 463 files, zero failures. No native work. No new provider/API test, SQL, deployment, domain change, phone activation or next action package.

Actual live counters remain the last verified backend41/14, historical non-acceptance12/0, original global16/10/requests2, phone0/0 dormant. All actual receipts, frozen stages and fixed grant `2026-10-14T14:07:20.536Z` remain immutable. The candidate needs Root review. The detailed historical400 cause, fresh-request live compatibility for the eventual selected URLs, full real route/current-info/quality/photo success and latency remain unproven.
