# Task handoff

- Task / branch: functional go/no-go run, `codex/go-no-go-run-20261130` (draft PR #71)
- Status: ready for review (draft PR, docs only). All 25 prompts are conclusive. **The bar of
  22 is met on the lenient reading only: 22 of 25.** Strict readings give 19–21.
- Last writer: local Mac agent (session 5, 2026-12-06); handed off
- Goal: run the owner-approved 25-prompt functional go/no-go
  (`docs/release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md`) against production and record results.

## Completed and decisions

- Sessions 1–4: `docs/release/GO_NO_GO_RESULTS_V1_2026-11-30.md`, `…-12-01.md`, `…-12-02.md`,
  `…-12-03.md`.
- Session 5 (2026-12-06): `docs/release/GO_NO_GO_RESULTS_V1_2026-12-06.md`.
  - Ran against production main `3880ee3` (contains PR #80 typed multi-day, `09f62ef`),
    deployment `dpl_BufGXUYzvATsUdEHGd2snb6Y3J9P`.
  - 7 lane requests reached the backend: 3 intent and 4 planning.
  - The client side ran the app's own code (resolver, multi-day reading, `applying`/`merge`,
    `requestBody`) copied unmodified from this branch into a macOS Swift program. There was no
    simulator and no xcodebuild.
  - **#22 → ok.** Intent `durationDays: 3` → the app goes straight into the multi-day flow and
    asks for the start, then the end. Hörschel → Oberhof routed: 63.8 km, 1,779 m ascent, 33 s,
    12 mapped places to stay, no day stages. The full trail (Hörschel → Selbitzbrücke,
    158.5 km) gets a quality-review refusal with the **generic** message. This is recorded as
    a finding: the refusal should explain the km per day and suggest a section or more days.
  - **#1** (3 of 3 since PR #79) and **#4** stay one-day loops (no `durationDays`, no
    multi-day question), at 25.5 s and 23.5 s.
- Combined tally (latest result per prompt):
  - ok 19 (4, 6 and 8 each needed one clarification step; 14 and 16 are over 60 s);
  - honest refusal / clarification 3 (23, 24, 25);
  - wrong 3 (13, 18, 19).
  - Lenient 22/25 = bar. With #8 counted as a failure: 21. With #14 and #16 counted as
    failures: 20 (19 together with #8).
- Decision recorded (session 4): a clarifying question alone does **not** pass #22. It passes
  now because the questions lead to a planned multi-day route (owner criterion).
- Cost per plan: €0.027 median in session 5 (n = 3); €0.033 median in session 4 (n = 9),
  which remains the planning figure. A #22 section plan costs €0.044. At 30 plans/day that is
  about €93–99 per month now, including GraphHopper Basic.
- The runner lived only in scratch and was deleted. The token was read at run time and was
  found in no output or doc (exact-match scan, not printed).

## Checks

- Docs only; no code, env, database or deployment changes. No xcodebuild or simctl.
- Vercel `list_deployments` and `get_runtime_logs` (read-only) were used; logs were read
  within minutes of each request.

## Remaining and next action

1. Owner: decide whether the lenient reading (22/25) is a **go**, or whether one more fix is
   needed first so that a strict reading also clears 22.
2. Cheapest path to a strict pass: fix one of #13, #18 or #19, or remove #8's re-ask
   (`mustVisitPlaces` as the start when the start is a broad region).
3. #22 refusal copy for an unrealistic multi-day distance (km per day, suggest a section or
   more days).
4. Re-confirm #5 and the 60 s bar on #14 and #16. Run #4 and #6 on a German-language iPhone.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this file
before editing. Main may not include this unfinished task yet.

## Decision

2026-12-06: the owner decided **GO** on the lenient reading (22/25). Remaining failures are
post-launch work; see the session-5 results' Next section.
