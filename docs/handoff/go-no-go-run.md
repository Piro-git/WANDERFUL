# Task handoff

- Task / branch: functional go/no-go run, `codex/go-no-go-run-20261130` (draft PR #71)
- Status: ready for review (draft PR, docs only). All 25 prompts are conclusive. The
  verdict is **NO-GO**: 21 of 25 on a lenient reading, 18–20 on a strict one. The bar is 22.
- Last writer: local Mac agent (session 4, 2026-12-03); handed off
- Goal: run the owner-approved 25-prompt functional go/no-go
  (`docs/release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md`) against production and record results.

## Completed and decisions

- Sessions 1–3: `docs/release/GO_NO_GO_RESULTS_V1_2026-11-30.md`, `…-12-01.md`, `…-12-02.md`.
- Session 4 (2026-12-03): `docs/release/GO_NO_GO_RESULTS_V1_2026-12-03.md`.
  - Ran against production main `876927d` (PR #79), deployment `dpl_P3Wcc…`.
  - Sent 29 lane requests: 14 intent and 15 planning.
  - Starts were resolved with Apple MapKit through unmodified copies of the app's resolver
    (`GeocodingService.swift`, `LocationResolution.swift`), run as a macOS Swift script.
    There was no simulator.
- Combined tally (latest result per prompt):
  - ok 18 (4, 6 and 8 each needed one clarification step; 14 and 16 are over 60 s);
  - honest refusal / clarification 3 (23, 24, 25);
  - wrong 4 (13, 18, 19, 22).
- Decision recorded: a clarifying question does **not** pass #22. Only #23–25 are marked as
  expected refusal or clarification.
- #1 passes 2 of 2 after PR #79, but the repair turn was never triggered (no
  `search_schema` failure in the logs). #5 routed once.
- Cost per plan: median €0.033 now and €0.066 from 2027. At 30 plans/day that is about
  €99 per month now and €128 from 2027, including GraphHopper Basic. The price source is the
  same as session 3.
- The runner lived only in scratch and was deleted. The token was read at run time and was
  found in no output or doc (exact-match scan, not printed).

## Checks

- Docs only; no code, env, database or deployment changes. No xcodebuild (about 2 GB of
  disk free).
- Vercel `list_deployments` and `get_runtime_logs` (read-only) were used; logs were read
  within minutes of each request.

## Remaining and next action

1. Product decision for #22: map typed multi-day trips to the multi-day flow, or refuse them
   honestly and amend the prompt doc. The intent decoder only accepts `loop` and
   `pointToPoint`.
2. Loop acceptance for bikes and valleys (#18, #19): offer an honest out-and-back or
   one-way plan. #13: test the hiking profile for `sac_scale` T2 paths.
3. Clarification friction: use `mustVisitPlaces` when the start is a broad region (#8).
   Match localized names and accept a sole same-locality candidate (#4, #6).
4. Then re-run 13, 18, 19 and 22, re-confirm 5, 14 and 16, and ideally run #6 on a
   German-language iPhone (about 12–16 lane requests).

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file
before editing. Main may not include this unfinished task yet.
