# Task handoff

- Task / branch: launch V1 scope / `claude/launch-v1-scope`
- Status: ready for review
- Last writer: local; handed off
- Goal: record the owner's V1 feature decision and what each feature still needs before launch.

## Completed and decisions

- Owner decision 2026-11-01: AI planning, payments, background Route Guidance, route weather and voice are in V1; accounts later.
- Added `docs/release/LAUNCH_V1_SCOPE_2026-11.md` with per-feature gates and three open owner decisions (payment path, weather approach, onboarding-v2).
- Added a pointer section to `AGENTS.md`.
- No source, configuration, flag, deployment or database change.

## Checks

Docs only. No build or test run on this branch. The findings cite a Release Simulator build and backend test run of `81ef09b` made on 2026-10-31 (build succeeded; 9 planner fixture tests fail, matching CI).

## Remaining and next action

Owner answers the three open decisions. Then: fix the red planner tests and the OSM refresh token, and plan the production backend (databases, App Attest, paid provider tiers).

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
