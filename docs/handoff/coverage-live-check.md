# PR #31 live coverage comparison

**19 November 2026. Blocked before live testing.** GitHub `main` was at `a2abc76c276ddd524484873ba692830cfad17d08`. The comparison branch starts at [PR #31](https://github.com/Piro-git/WANDERFUL/pull/31) head `bb4076e240b626ac9fca64142f847376afb00abc`. The live deployment's association with `main` was unverified.

| Case | Before (production) | After (PR #31 locally) | Verdict |
| --- | --- | --- | --- |
| Stubai, Tyrol hiking loop | Unrun | Unrun | Not measurable |
| Yosemite hiking loop | Unrun | Unrun | Not measurable |
| Kyoto hike | Unrun | Unrun | Not measurable |
| Lisbon riverside bike ride | Unrun | Unrun | Not measurable |

**Calls and cost.** Production planning 0/4, local live plans 0/4, and zero failed requests or retries. No provider calls were made. Per-request cost and latency are unavailable for all four cases.

## What blocked the comparison

- The documented `Configuration/PersonalTest.xcconfig` containing production owner-lane access was absent in this checkout. The lane's documented daily cap gives no remaining count. The source for `GET /api/personal/healthz` reports readiness only, and the lane's bearer request counter is per instance. No documented read-only balance check was found for this lane, so four available planning slots could not be established.
- The local bench's documented `backend/.env` was absent. It needs `GOOGLE_API_KEY`, `GRAPHHOPPER_API_KEY` and `DYNAMIC_RESEARCH_USER_AGENT`. Matching the production lane also requires confirming its grounded-research protocol, model and enabled place sources, including Geoapify if in use. No other credential locations were searched.
- There is no current evidence for place resolution, the 100 m endpoint checks, GraphHopper geometry or statistics, named highlights near the path, wish coverage, quality review, or failure messages. The November 6 live receipt covers an older deployment, and the PR coverage replay uses fixture geometry and provider responses.

## Resume and merge recommendation

**Do not merge yet.** Keep PR #31 in draft until the four live pairs can be measured. Restore access through the documented mechanisms, verify the production deployment against current `main`, and establish at least four available production slots without a planning probe.

Use the existing Stubai and Yosemite prompts from `scripts/eval/guide_cases.json` and the Kyoto and Lisbon prompts from `backend/evaluation/routeQualityBench/coverageCases.json`. Confirm the intended public points before sending any requests. Send the same `web_and_map` schema 3 body to both sides for each case. The guide procedure uses one planning POST per case. The remote route-quality bench also sends an intent POST, which would exceed the four-call production budget across four pairs. The fixed-anchor request measures routing to the supplied points. Live place resolution remains unverified unless measured independently within the authorized budget.
