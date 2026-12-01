# Task handoff

- Task / branch: functional go/no-go run, `codex/go-no-go-run-20261130` (draft PR #71)
- Status: ready for review (draft PR). Partial run: 20 of 25 prompts conclusive.
  The verdict is already NO-GO.
- Last writer: local Mac agent (session 2 write-up, 2026-12-01); handed off
- Goal: run the owner-approved 25-prompt functional go/no-go
  (`docs/release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md`) against production and record results.

## Completed and decisions

- Session 1 (2026-11-30): 18 prompts run, against backend `99ade97`. See
  `docs/release/GO_NO_GO_RESULTS_V1_2026-11-30.md`.
- Session 2 (2026-12-01): 15 lane requests sent, against the backend of PR #73 +
  PR #77. Production serves `cce1899`; PRs #75 and #76 do not touch `backend/`.
  - Results, the combined verdict and the cost table are in
    `docs/release/GO_NO_GO_RESULTS_V1_2026-12-01.md`.
  - The Mac went into deep sleep on battery mid-run. Eight requests stalled on the
    client, and #17, #18, #19 and #22 are recorded as inconclusive.
  - The previous agent crashed before committing. This write-up used its local redacted
    outputs and sent no new requests, because the Mac was on battery.
- Combined tally: ok 10, honest refusal 2, error or wrong 8, inconclusive 5.
  - Best case 17 of 25, against a bar of 22: **NO-GO**.
- Latency: successes now take 52–60 s, against 75–96 s in session 1.
  Intent timeouts are unchanged at about half of all calls, now at 24 s.
- Grounded web research came back "unavailable" in both new plans.
- Cost per plan is an estimate: about €0.08 / €0.13 / €0.49 (min / median / max) at
  today's Gemini prices. Call counts are measured; token volumes are not, because
  runtime logs expire after 1 hour on Hobby.
- Raw responses and the runner scripts stay in a local temporary folder: not committed,
  and they hold no token (checked by exact match, without printing it).

## Checks

- Docs only; no code changed, so no build or tests. No xcodebuild, per the task brief.
- Vercel `list_deployments` (read-only) confirmed the production commit.
  `get_runtime_logs` returned nothing for the run window because of 1-hour retention.
- Token scan of the scratch outputs and the staged diff: no match.

## Remaining and next action

1. Fix the intent hangs (`backend/src/parseIntent.js`; deadline in
   `backend/src/operations/productionConfiguration.js`) and make the web-research phase
   land or skip it (`backend/src/dynamicResearch/planner.js` `loadInitialResearch`).
2. Third session, **Mac on AC power** with `caffeinate -dimsu`, on a fresh lane day
   (about 27–35 requests):
   - re-run 17, 18, 19 and 22;
   - re-check 1, 2, 5, 8, 11, 14 and 24;
   - re-check 13 once and 9 twice;
   - run 4 on the simulator with Apple geocoding.
   - Read `get_runtime_logs` within 1 hour of each request to capture real token counts.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
