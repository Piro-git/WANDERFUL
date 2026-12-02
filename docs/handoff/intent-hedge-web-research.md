# Intent hedging and initial web research

- Branch `codex/intent-hedge-web-research`, based on `origin/main` at `cce1899ab52b8fae4b02406d7be3fe15aca0a97c`.
- Status is ready for draft review and offline checkpoint. A controlled live retest is still open.
- Goal is to recover hung Gemini intent requests, stop spending on unavailable initial web evidence, and measure provider usage by phase.

## Findings and changes

- The first valid Gemini intent wins. A second identical request starts at `INTENT_PROVIDER_HEDGE_DELAY_MS` (default `10000`, range `1000`–`20000` ms) if the first is still pending. The existing early transient retry can use that same second attempt. Both share `INTENT_PROVIDER_TIMEOUT_MS` (existing default `24000` ms), and the backend aborts unfinished attempts when one wins, the deadline expires, or the caller cancels. Metered verification keeps a single attempt.
- The interactive planner caps the entire initial web phase at 20 seconds in `backend/src/dynamicResearch/composition.js`. `perform` in `backend/src/dynamicResearch/planner.js` enforces that cap through a phase signal and `loadInitialResearch` converts the timeout or an optional validation failure into `webResearchStatus: unavailable`. The configured GenerateContent factory is the staged adapter. It validates Google Search, then sends a separate URL Context call before accepting an envelope. The previous run recorded initial web phases up to 31.6 seconds in `docs/handoff/backend-latency-v1.md`. A structured fixture reproduces the failure at 12 seconds for search plus 9 seconds for a valid readback and confirms delivery when the readback instead takes 7 seconds.
- The latest 25 runs have no phase timings or response shape evidence here. The timeout is a reproduced failure mechanism. Historical fixtures also reproduce missing search metadata and mismatched URL readback, so the exact distribution of failures remains open. Initial interactive web research now skips the call before reserving a generation unless `DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED=true` (default `false`). The existing unavailable status remains explicit. Map discovery, current-information research, quality review and the metered verification composition retain their existing paths.
- `provider_call_usage` records exact disclosed input, output and thought token counts and search query or call counts, with closed phase, call and outcome labels. It covers intent attempts, initial search and URL readback, current-information search and extraction, quality review, itinerary selection and optional narration. Unknown counts are `null`; a local abort does not prove that the provider charged zero. Public Vercel and private loggers emit the records without request content.

## Checks

Node 22.22.3 with an isolated environment and synthetic provider fixtures. `npm ci --ignore-scripts --no-audit --no-fund`, `npm run build`, `npm test`, `node --test backend/quality-gates/routeAcceptance.test.js`, and `node backend/scripts/configure-research-app.js --check` all passed on the branch and `origin/main`. The branch had 2,488 passed, 18 skipped and zero failures. Main had 2,475 passed, 18 skipped and zero failures. The route acceptance gate passed 10 of 10 on each. `git diff --check` passed. No live or iOS checks were run.

## Remaining verification

- On a capped verification lane, confirm the effective protocol and model and compare the gated default with a small opt-in trial. For each stage collect elapsed time, HTTP outcome, finish or interaction status, closed query metadata state, source and read counts, and the precise validation reason or phase cap. Use the existing response summaries and usage events with no raw prompts, URLs or provider bodies. Confirm which validated evidence reaches the final route and whether the opt-in can reliably fit the 20-second cap.
- Repeat the intent cases and compare the timeout and hedge-win rates, latency percentiles, usage visibility and billed provider totals. Pair the intent and planning invocations in the test harness. At one intent parse per plan, the extra intent dispatch is capped at one per plan, or 30 additional dispatches across 30 plans. The default saves one initial grounded search dispatch per applicable plan and any URL readback that would have followed. Separate current-information costs still count. Reconcile aborts and undisclosed usage with the provider's billing totals before pricing the tradeoff.

## Continuation

Fetch the task branch, preserve existing work, verify its head and review the draft PR before the controlled retest.

## Review fixes — 2026-12-02

Two independent reviews (Claude, Codex) ran on head `1b5a946`. Fixed:

- A Google answer missing `activityType`/`routeType` (for example `{}`) is now `invalid_provider_response` and can no longer win the hedge.
- Error precedence: when both attempts fail, a failed hedge never replaces the primary's error; an early retry's error stays final, as before hedging.
- Deadline: a failure processed after the deadline now returns `intent_timed_out`, like the success path.
- Copy: with initial web research skipped, the route note reads "Web sources were not checked for this route…" / "Für diese Route wurden keine Webquellen geprüft…" (`webResearchStatus` stays `unavailable` for the app).
- Tests added: primary-error precedence in both completion orders, empty answer cannot win, caller cancel during a hedge, skipped-research wording.

Checks (Node 22.22.3, branch up to date with `origin/main` `cce1899`): `npm ci --ignore-scripts`, `npm run build` pass; `npm test` 2,492 pass / 0 fail / 18 skipped; route acceptance 10/10; `configure-research-app.js --check` passes.

Live follow-up: in the go/no-go re-run, compare `provider_call_usage` hedge-sent/hedge-win counts against billing before keeping the 10 s default. Leave `INTENT_PROVIDER_HEDGE_DELAY_MS` unset in Vercel unless needed (an invalid value disables intent parsing).
