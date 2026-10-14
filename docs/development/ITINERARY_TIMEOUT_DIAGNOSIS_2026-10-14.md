# First itinerary timeout: offline evidence and small candidate

The exact provider-side cause is unknown. The candidate reduces input repetition and explicitly lowers thinking only for the bounded itinerary tool decision. It does not establish live latency, successful routing, or the cause of the earlier source-read400. No deadline, provider/model identity, source, geometry or quality threshold is loosened.

## Actual evidence

The source-context job on `196ea7d58b6f53eee13400a549e9ba2d1529f090` completed as FAIL with4 Google/1 GH. Intent, geocode, grounded search and source read were HTTP200; source-read metadata contains2 reads. The first itinerary interaction ended after30004ms with no captured HTTP response. Public/private error `timed_out`, stage `planner_interaction_http`. Web45,054ms, model30,004ms, discovery2,437ms, access2,093ms; plan80,539ms and entire job102,229ms. The planner knew22 places; no route/current-information/quality/media stage completed.

Exact result SHA256 `cee00e0b4bcd42eb77da41adb4e0b78b092971e33e369cb05679fe03c21e5871`; receipt `8f5a395ea3b181dc26f9eff854c64ee0c1c45b0cc07601e7d7cffd5d7feea490`. Root's independent review is retained privately. Actual outbound itinerary bytes, input/output/thinking token counts and provider queue/compute timings were not retained. No claim that22 places, thinking, a tool schema or a particular source caused the timeout is justified. A network stall or provider load also cannot be ruled out.

## Code and official protocol checks

* `gemini.js` uses one synchronous stateless Interactions request with a30,000ms deadline, no retry, no streaming and no explicit generation configuration. Three client-function schemas cover discovery, name resolution and routing. The source/model/date remain unchanged.
* Interactions supports `store:false` with manually supplied history. Returned steps/signatures must remain intact in stateless continuation. The candidate preserves input and provider steps; it adds no stored conversation or extra calls. [Interactions](https://ai.google.dev/gemini-api/docs/interactions-overview), [Thinking](https://ai.google.dev/gemini-api/docs/thinking).
* Current official model docs list `gemini-3.8-flash` thinking levels low/medium/high, default medium. Minimal is unsupported. Google documents `generation_config.thinking_level` and warns that a small output-token cap can truncate reasoning rather than allocate less thinking. Candidate uses low only for this exact model's itinerary adapter, with no output-token cap. Research, conditions and independent quality review keep their existing policies. Lower thinking may reduce reasoning quality; existing evidence validation and independent quality review still reject invalid results. No performance gain is asserted. [Thinking](https://ai.google.dev/gemini-api/docs/thinking), [Model](https://ai.google.dev/gemini-api/docs/models/gemini-3.8-flash).
* Planner supplies original prompt, constraints, current local conditions, all grounded research blocks and complete discovered records, then access evidence, spatial hints and remaining-call advice. Search suggestions HTML is already excluded. Grounded passages/citation spans are not arbitrarily summarized: shortening them risks removing a required highlight or invalidating source binding. Tool descriptions contain validation-relevant guidance and are retained. The actual first turn has no previous model output to prune; subsequent signed steps remain intact.
* Spatial hints supplement at most12 candidates, without excluding the other full records. Their66 pair objects repeatedly sent two long IDs and two long field names. That repetition is demonstrable offline even though the actual HTTP payload is unavailable.

## Small candidate

1. Set `generation_config: {thinking_level:'low'}` only in the exact `gemini-3.8-flash` itinerary adapter. Other models and other adapters retain their policies. One attempt and30s deadline remain.
2. Encode the same66 pair relationships as tuples with explicit column names and zero-based indices into the unchanged candidates array. Every source-ID relationship, distance, lower bound, candidate, access state and limitation is retained. Tool calls must still use actual IDs; numeric indices cannot pass routing validation. No ranking, candidate filtering, preselected circuit or fabricated route is added.

This is a candidate optimization, not a proven repair of the live timeout. Low thinking can choose worse itineraries or use more turns; compact tuples can be harder for a model to interpret. Fixture tests prove retained data and contract enforcement, not model comprehension or outdoor quality.

## Size evidence and tests

A synthetic22-place request compared against the exact previous selection-hint implementation contains6 history steps and3 tool schemas. Schema size2,158bytes; fixture source blocks157bytes. Pair representation changes from7,795 to1,133bytes including new column names; total hints10,461 to3,999bytes. Full JSON request changes33,572 to26,505bytes, saving7,067bytes (21.05%). These are UTF-8 byte measurements, not token counts, the historical prompt or latency. All22 complete places remain available, including successful selection of the22nd highlight outside the12-row hint table.

38 focused tests pass. Six new tests cover exact signed input/tool preservation, model-specific thinking, lossless pair expansion for loop and point-to-point, all22 records/highlight retention, delayed31s HTTP, parent deadline before routing, scarcity during routing before quality/media, cancellation propagation and exactly-once call reservations. Timers and Date are virtual; no30s wall-clock wait.

The regression batch produced405 passes and8 environment failures solely from forbidden localhost listen (EPERM). Those8 local HTTP flow tests pass when rerun with localhost permission and synthetic providers; combined413 distinct tests pass, zero skips or unresolved failures. Fourteen disposable PostgreSQL tests with34 composed-worker scenarios pass; build checks466 JavaScript files. Synthetic successful routes/photos remain fixture evidence only.

## Time budget decision and remaining options

The30s per-call cap and150s planner /160s native envelope remain unchanged. A virtual31s reply still times out; a shorter remaining parent deadline cancels the adapter first. Work already cancelled cannot start routing/quality/media, and attempts are never refunded or retried. Scarcity after selection aborts a pending route and prevents quality/media; it does not guarantee a minimum reserved window for those stages.

There is currently a hard shared time deadline, but no calibrated per-stage wall-time reservation analogous to call-count holds. The live run spent about50.5s before selection. Extending selection to45–60s could take time from the still-required routing/current-information/quality/media sequence and the stricter120s acceptance threshold. It is therefore not justified by a single30s timeout, and no extension is included.

If this small candidate is insufficient, the next reviewable options are:

* Collect bounded numerical input-byte/token/phase timings during a separately authorized run, without retaining raw prompts/coordinates/signatures. It improves attribution but is not itself a latency fix and costs another approved run.
* Introduce a request-wide time allocator that caps each call at remaining time minus explicit later-stage windows and rejects before spending when those windows cannot fit. It needs measured stage distributions and a product decision on minimum useful windows; arbitrary reserves would shorten current requests and may increase failures. No such allocator or expanded deadline is included here.
* Retain medium thinking if independent live quality evidence shows low is insufficient; the lossless size optimization can be evaluated separately. No model/provider migration is proposed.

No new action package, SQL, activation, deployment, provider call, native change, push or merge. Last verified actual baseline remains backend45/15, phone0/0 dormant, global16/10/requests2, old-nine digest `1e964ffee0aba299cab7cbe4d11eae31`, fixed grant `2026-10-14T14:07:20.536Z`. Spent source-context remainder7/2 is not permission. Submit this candidate for Root review before any next step.
