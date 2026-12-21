# Hiking routing Phase 25

Branch `codex/hiking-routing-phase25` continues Phase 24 at f81e42d with main 4cabc8b already incorporated. Backend draft only. No deployment, config or data changes.

## Decisions

- For interactive single-day hiking loops with a forest request and usable shaping points, try a distinct sourced circuit even if the first accepted route looks adequate. Keep two route calls in reserve, recheck time before starting the optional call and give it a 4.5 second cancellation signal. No change to plan limits. A plan may consume one more routing request.
- Compare accepted paths from the same provider with the same selected stops in order. Preserve reached wishes and recheck local restrictions. A successful wish repair supersedes the original comparison. Automatic start selection remains off. The alternatives use the same start.
- Reuse the existing paired forest lookup (24 samples per path). Treat the result as an estimate. Missing, invalid or declining woodland evidence cannot promote a contender. Require at least three extra woodland hits or a meaningful improvement in walking evidence. Check street runs, path and track shares, pavement bounds, reverse overlap, effort and target distance. A path classification alone does not establish a natural surface.
- Margins are provisional. The distance error may grow by at most three percentage points. Allow at most 50 m more reverse overlap and 100 m more continuous street. Retain all existing hard acceptance checks. No change to multi-day or point-to-point ranking.

## Checks and next action

Node 22 build passed (613 files), 90 focused tests and 10 route acceptance tests passed. Research configuration verified. Full suite passed 2,733 with 18 skips and one historical diff-check failure. The checkpoint whitespace diff output is identical on origin/main and Phase 24. Task diff clean. No full main rerun, iOS changes or device tests. Offline fixtures verify selection, not real-world improvement. Live provider approval pending. Next compare public Lüneburg loops with the same departure and independently available woodland samples, including timeouts and provider gaps.
