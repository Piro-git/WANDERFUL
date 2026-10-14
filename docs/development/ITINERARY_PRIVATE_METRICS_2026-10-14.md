# Private itinerary instrumentation, offline candidate

This small addition to reviewed candidate `1c8f6f7a22788ff8cf2e1fa447d4b26613238cdb` captures bounded measurements through the existing private per-turn diagnostics path. It does not prove a live timeout fix. No new live action package is prepared.

The adapter serializes the request once and measures the exact UTF-8 string supplied as the HTTP body. It reports that number and the configured call deadline before transport, so those values survive a timeout. The thinking enum records the explicit setting sent (`low` for the existing exact-model policy); `provider_default` means no setting was sent, not that a particular provider default was measured.

At this pre-request report the planner snapshots its remaining wall-time allowance. Effective deadline is the minimum of that allowance and the configured call deadline. It is a known upper bound, not a reserved stage window or a promise: caller cancellation can stop the request earlier. Reporting is closed when the turn finishes, so late callbacks cannot mutate the recorded turn. There is no time allocator, extension, retry or additional provider request.

Only `usage.total_input_tokens`, `usage.total_output_tokens` and `usage.total_thought_tokens` from a parsed response are projected to input/output/thought counters. These are documented Interactions response fields. Missing, malformed or out-of-range values are omitted; zero remains a legitimate value. No raw usage object, alternative field guess, token estimate or sum is retained. [Google Interactions API reference](https://ai.google.dev/api/interactions-api).

## Private field contract

All numbers must be safe integers within the inclusive ranges below. The ranges are diagnostic admission bounds, not new transport/model limits. Values outside them are omitted without changing the planning outcome.

| Field | Allowed range or enum |
| --- | --- |
| requestBytes | 1–2,097,152 |
| thinkingMode | provider_default, minimal, low, medium, high |
| callDeadlineMs | 50–30,000 |
| remainingPlannerMs | 0–150,000 |
| effectiveDeadlineMs | 0–30,000 |
| inputTokens | 0–1,048,576 |
| outputTokens | 0–65,536 |
| thoughtTokens | 0–65,536 |

The mode allowlist is only a diagnostic projection; it does not enable other modes. Both `safePrivateFailure`/`safePrivateProgress` and the final private logger filter these fields. The existing maximum of 16 model turns and bounded turn duration remain. Prompts, places, coordinates, URLs, signatures, arbitrary text and extra provider fields are never copied into the metrics. Existing endpoint success/failure projection is reused; public planning output is unchanged.

## Validation

Eight new synthetic tests pass. They cover exact UTF-8 bytes with multibyte input, sent thinking versus omitted/default configuration, documented usage and absent usage, finite integer bounds, closed enum and redaction at both logger boundaries, successful private reporting, unchanged 30s timeout, an earlier 20s parent timeout, exactly one charged attempt, no route after cancellation, late callback exclusion and a throwing diagnostic consumer. Virtual timers replace wall-clock waiting; all provider responses are fixtures.

The combined regression has 421 passing tests, zero failures and zero skips. Its existing local HTTP fixtures ran with localhost permission and no provider credentials. JavaScript build checks 468 files with zero failures. SQL was not changed, and the prior candidate's disposable PostgreSQL evidence remains historical; it was not rerun for this instrumentation-only patch.

The 30s per-call, 150s planner and 160s native envelopes, itinerary/source/routing/quality policies, durable reservations, SQL, activation and native tree are unchanged. No paid call, deployment, phone activation, push or merge occurred. The last actual live run remains a failure at first itinerary timeout (4 Google / 1 GraphHopper); its exact receipt and linked evidence are preserved. Root must review this candidate before any new live proposal.
