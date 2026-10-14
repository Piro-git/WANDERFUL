# Direct intent response contract and private diagnostics — 2026-10-14

Offline product repair based on `8bd38debbb7e9e0d2c9b9f3bffd30cba95900107`. This is not a live acceptance, deployment package, new budget authorization, or phone readiness claim.

## Evidence and uncertainty

The previous live job `8e75e73e-d97a-4e5a-8fec-6280674e95ef` failed after one Google intent HTTP 200 response and zero GraphHopper calls. Its stored diagnostic was unclassified, with no validated intent. The original result and receipts remain unchanged. They do not prove a response-schema error, malformed JSON, timeout, or any other specific underlying cause.

Synthetic reproduction on the baseline demonstrates four distinct defects: known IntentParseError codes were discarded by the private diagnostic projection; an incomplete interaction with valid text was accepted; JSON null was spread into an object by premature repair and became a remoteAI intent; a JSON document split across text blocks was truncated to its first block. Forbidden keys on an existing object were already preserved by the spread and rejected; no historical loss of those keys is claimed.

## Contract audit and change

The current request uses `/v1beta/interactions`, a configured `gemini-3.8-flash`, and a text JSON response format with schema. That format is documented; no request-body repair was justified. The REST response has interaction status, steps, and typed model-output content. SDK convenience properties are not interchangeable with the wire envelope. See the [Interactions reference](https://ai.google.dev/api/interactions-api) and [model documentation](https://ai.google.dev/gemini-api/docs/models/gemini-3.8-flash).

The [official OpenAPI schema](https://ai.google.dev/static/api/interactions.openapi.json), inspected 2026-10-14, describes an array of steps without a one-output cardinality guarantee. The parser therefore preserves all typed text blocks across all model-output steps in wire order. It requires completed status and rejects recorded interaction/step errors. JSON parsing still requires a single complete document: additional answers, prose, fences, and malformed JSON are not salvaged. Empty output, invalid content, missing output, and incomplete status have distinct reasons. Non-completed states include queued and deprecated budget_exceeded.

For this direct text-only request, no tools, agent, previous interaction, or conversation history are sent. The thought/model_output step allowlist is a request-specific policy: thought data is ignored, and tool/input steps are rejected as unexpected. It is not a claim that every Interactions API mode uses only those types. Optional metadata and text annotations do not affect extraction.

Raw parsed JSON now reaches sanitizeIntent before repair. Its existing object-root and forbidden-route-fact checks run first; its existing valid-object intent normalization stays intact. This is not a new full JSON-schema validator. Google and OpenRouter share that ordering correction.

## Private projection

A small closed module defines intent codes, stages, reasons, provider states and bounded integer metrics. The error is projected again through safePrivateFailure and the private logger. Metrics are observed HTTP status/body bytes and configured response/deadline limits; out-of-range values are omitted. No prompt, coordinate, URL, response text, error message, stack, cause or key is copied into those diagnostics. Public error mappings remain unchanged.

Stages distinguish request/configuration, HTTP, bounded body read, provider-envelope JSON, interaction response, intent JSON, and intent schema. Timeout and caller cancellation retain the stage at interruption. The existing single bounded stream read, one provider attempt, abort handling, lease margin, 15-second default deadline and 65,536-byte default response limit remain unchanged, as do configurable bounds. Configured provider failure never falls through to deterministic mock parsing.

The stricter REST extraction is enabled only by direct parseIntentEndpoint. Other consumers of the existing googleResponseText compatibility helper (selection, preparation, research-led itinerary) retain their previous behavior; they were regression-tested but not redesigned here.

## Verification

All provider responses are synthetic and test processes receive credential-cleared environments.

- 82 targeted tests: both providers, documented response forms, ordered blocks/steps, every forbidden route-fact key, invalid JSON roots, private projection/leakage, HTTP errors, cancellation, timeout and bounded body behavior.
- 115 relevant regression tests: owner endpoint, composed native-request backend flow, selection, preparation, route candidate, route acceptance, metrics and latency.
- 14 local itinerary-metrics PostgreSQL tests including 37 worker scenarios. Three new HTTP-200 failure scenarios persist exact safe response/JSON/schema diagnostics with one Google attempt and no downstream call.
- 14 local predecessor source-context PostgreSQL tests. These ran before the final removal of the unsupported one-output constraint; their valid single-output fixture also passes in the final current-worker suite.
- JavaScript syntax check: 472 files, zero failures; git diff whitespace check clean.

Two broader Owner tests initially failed identically on untouched baseline code. Isolated diagnosis established outdated fixtures: the request assertion expected no generation_config despite the already-existing itinerary thinking_level=low, and synthetic tool responses omitted requires_action status. Updating only those test inputs/assertions made all 13 Owner tests pass on the unchanged baseline. The candidate carries the same correction and preserves full route/three-place, Google 5 or 7 / GraphHopper 1, reservation-before-fetch and lease-release assertions. No separate Owner product defect was established by these failures.

Existing historical-phase tests also execute the current intent parser. Their direct-intent fixtures now use documented completed/model_output envelopes; SQL and historical execution receipts are untouched. Eight older phase suites received the same fixture-only correction but were not rerun separately; all changed files passed syntax checking.

## Remaining gate

No live provider request, database write, deployment, retry, domain change, push, native modification or phone activation was performed for this repair. Root must independently review the immutable candidate. A new concrete human-approved one-shot package is required before another live acceptance; prior spent grants and unused call capacity are not retry permission. The actual first-intent failure, subsequent itinerary performance, GraphHopper route, Wikimedia reachability and iPhone flow remain unproven by these offline tests.
