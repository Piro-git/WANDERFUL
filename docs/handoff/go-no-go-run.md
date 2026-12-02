# Task handoff

- Task / branch: functional go/no-go run, `codex/go-no-go-run-20261130` (draft PR #71)
- Status: ready for review (draft PR, docs only). 24 of 25 prompts conclusive; the
  verdict is **NO-GO** (18 of 25 against a bar of 22).
- Last writer: local Mac agent (session 3, 2026-12-02); handed off
- Goal: run the owner-approved 25-prompt functional go/no-go
  (`docs/release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md`) against production and record results.

## Completed and decisions

- Session 1 (2026-11-30): `docs/release/GO_NO_GO_RESULTS_V1_2026-11-30.md`.
- Session 2 (2026-12-01): `docs/release/GO_NO_GO_RESULTS_V1_2026-12-01.md`.
- Session 3 (2026-12-02): `docs/release/GO_NO_GO_RESULTS_V1_2026-12-02.md`.
  - Ran against production main `47533b4` (PR #78).
  - Sent 34 lane requests: 18 intent and 16 planning. Mac on AC power with caffeinate.
  - Re-ran 17, 18, 19 and 22; re-checked 1, 2, 5, 8, 11, 14 and 24; re-checked 13
    once and 9 twice; regression checks on 3 and 12. Gave #1 and #8 one user-style
    retry each.
  - #4 not run: 3.1 GB of disk free, below the 8 GB minimum.
- Combined tally (latest result per prompt):
  - ok 14; honest refusal / clarification 4 (including #22's start-place question);
    error or wrong 6 (1, 5, 8, 13, 18, 19); inconclusive 1 (#4).
- Intent timeouts are fixed in practice: 1 of 18. The hedge was sent on 83 % of intent
  requests and won 20 % of those.
- Latency: success median 46 s end to end; 6 of 8 under 60 s.
- Cost, measured from `provider_call_usage` logs:
  - per plan: median €0.044 now and €0.087 from 2027; max measured €0.091;
  - at 30 plans/day: about €108 per month now and €147 from 2027, including
    GraphHopper Basic.
- The runner lives only in the session's scratch directory, not in Git. It reads the
  token at runtime. The token was found in no output or doc (exact-match scan, not
  printed).

## Checks

- Docs only; no code, env, database or deployment changes. No xcodebuild (not enough
  disk).
- Vercel `list_deployments` (read-only) confirmed the production commit before the run.
  `get_runtime_logs` was read within minutes of each request.

## Remaining and next action

1. Fix the planning failures; each has a file pointer in the session 3 document:
   - one bad `search_places` call aborts the plan (#1);
   - loop acceptance with no repair for bike loops or valleys (#5, #19);
   - lake or region centroid anchors (#18, #8);
   - no GraphHopper connection Zermatt → Riffelsee, possibly the `foot` profile's
     `sac_scale` limit (#13).
2. Then re-run 1, 5, 8, 13, 18 and 19 (about 12–20 lane requests). Run #4, and
   re-check 8, 13 and 18, on the simulator with Apple geocoding once at least 8 GB of
   disk is free.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
