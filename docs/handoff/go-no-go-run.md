# Task handoff

- Task / branch: functional go/no-go run, `codex/go-no-go-run-20261130`
- Status: ready for review (draft PR). Partial run; the verdict is already NO-GO.
- Last writer: local Mac agent; handed off
- Goal: run the owner-approved 25-prompt functional go/no-go
  (`docs/release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md`) against production and record results.

## Completed and decisions

- Ran 18 of 25 prompts through the owner's personal test lane on the production
  backend (serving `99ade97` = `origin/main`). App Attest cannot be signed yet, so this
  is the only lane.
- Requests replicate the app's typed-prompt flow: `parse-intent`, then `llm-plan-route`
  (schema 3). The deviations are a Nominatim stand-in for Apple geocoding and a
  simulated Marienplatz location for the two "near me" prompts.
- Results, verdict and fix hints: `docs/release/GO_NO_GO_RESULTS_V1_2026-11-30.md`.
- Raw responses and the runner script stayed in a local temporary folder: not
  committed, and they hold no token.

## Checks

- Personal lane health check: ready. Daily cap reached after exactly 40 requests
  (41st → 429).
- No code changed, so no build or tests were run (docs only). No xcodebuild, per the
  task brief.

## Remaining and next action

1. Fix the intent-step timeout (16 of 29 calls hit the 15 s deadline) and the end-to-end
   latency (75–96 s against the 60 s bar). See "Top problems" in the results doc.
2. Second session after the cap resets:
   - run 12, 14, 15, 17, 18, 19 and 22;
   - re-run 1, 2, 5, 8, 11 and 24 after the intent fix;
   - re-run 4 and 13 on the simulator with Apple geocoding.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
