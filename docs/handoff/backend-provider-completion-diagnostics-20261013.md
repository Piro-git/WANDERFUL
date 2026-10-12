# Provider completion lifecycle diagnosis

Task branch: `codex/backend-phone-20261012`; local review candidate only. No phone/native change, deployment or new live allowance is made by this checkpoint.

The real private phone flow completed two P256 session exchanges and remote intent. Google web grounding returned HTTP200, then the parser rejected its lifecycle field through `provider_not_completed` before reading source pages, place planning or routing. The exact enum value was not emitted by the preceding closed logger and the transient response body was not retained. Therefore token exhaustion, requires-action, failure, malformed status and protocol/case mismatch are possibilities, not proven diagnoses. HTTP200 is not completed research.

The completion guard remains unchanged. A small observability correction now emits only documented non-completed states or the fixed `unrecognized` marker, through the private closed logger. Arbitrary status values, bodies, continuation tokens, interaction IDs, URLs and prompts are never copied. No polling, background mode, store=true or automatic retry is added. Relevant offline status fixtures and existing grounded-source/auth/budget tests pass; actual future enum classification needs a separately authorized live operation.

The current one-intent/one-plan entitlement has been consumed. Unused provider ceilings are not permission to retry. Preserve the old and supplemental ledgers and frozen expiry. Root reviews this immutable candidate before any deploy; any later live scope is separate. Main, the production source and the native artifact are not updated by this local checkpoint.

Primary contract: https://ai.google.dev/api/interactions-api. Current documented states include completed, in_progress, requires_action, failed, cancelled, incomplete, queued and deprecated budget_exceeded. Non-completed or unrecognized states still fail closed.
