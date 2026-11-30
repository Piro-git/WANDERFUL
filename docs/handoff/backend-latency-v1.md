# Backend latency for V1

- Branch `codex/backend-latency-v1`, based on `origin/main` at `99ade97`
- Status: implementation ready for draft review on the local Mac
- Goal: reduce end-to-end intent and plan latency while preserving measured geometry and source checks

## Baseline and changes

The functional run in [PR #71](https://github.com/Piro-git/WANDERFUL/pull/71) recorded 16 intent timeouts in 29 attempts at 15 s and 61–84 s for successful planning requests. Six routed records from read-only Vercel logs had these phase ranges. Initial web research took 2.5–31.6 s, model selection 4.2–17.1 s, map search 1.4–18.4 s, current information 16.9–23.5 s, quality review 7.7–17.0 s and routing 0.04–0.25 s. Swift resolves place anchors ahead of schema 3. Point-to-point resolution can use the known start to disambiguate the destination.

- The Google intent parser uses a shared 24 s provider deadline by default. One early retry covers network errors and HTTP 502, 503 and 504 inside that deadline. An exhausted deadline, rate limits, invalid responses and private metered verification calls keep a single attempt. The preflight, personal-test and owner service use the shared default. Intent stays separate because it supplies the place anchors, activity, constraints and clarification state the iOS app needs.
- The interactive planner overlaps initial category discovery and regional conditions with grounded web research. After measuring the route and any wish repair, it starts corridor research, evidence and media while the quality review proceeds. The combined conditions are applied before the route can be returned. Initial web research keeps its search and verified readback. For current information on the GenerateContent protocol, the backend reads the validated search URLs directly and extracts from actual page passages, eliminating the extra Gemini URL Context call. Independent page reads overlap. Time limits are 20 s for initial web research, 14 s for corridor research, 10 s for review and 3 s each for optional route evidence and guide narration. Known restrictions still block and missing evidence is disclosed. The optional guide already uses measured facts and is off unless enabled.
- Applying the new caps and overlap to those six observed phase breakdowns gives about 39–51 s of accounted planning time, with a median near 43 s. This is an estimate from prior samples, before intent, native geocoding and unmeasured overhead. It gives a typical plan a path under 60 s end to end. Slow selection, correction and source fallbacks can still exceed the target.
- A direct foot plan can retry an explicit GraphHopper disconnection once with relaxed snap exclusions, identical endpoints and the existing 100 m snap and geometry checks. The Zermatt run used Nominatim. The live provider response and Apple's destination coordinate still need confirmation. A rejected retracing loop can try a distinct circuit from the same sourced pool before another model turn. Required wishes and backtracking thresholds still apply. Keswick repeatability remains unverified.
- iOS uses the existing local 09:00 trip-time option for a plain “tomorrow morning” or “morgen früh/vormittag” request when the date picker has no selection. The backend repairs a self-reference contaminated by that time phrase. An explicit Everest summit request receives a localized mountaineering refusal and the personal build propagates it without standard-routing fallback. Lake-wish copy reports what the lookup found. Proximity to a lake or a mention in research does not establish a lake visit or verified views.
- The V1 iOS client gives schema 3 planning 160 s in the HTTP request and 260 s at the caller including first-install authorization. Intent has a 60 s HTTP timeout and a 100 s planning allowance on this lane. Its existing retry handles session expiry. `BackendRouteGateway` is the separate 30 s standard route path, and the older outdoor planning client has a 30 s request timeout. The V1 latencies observed in PR #71 fit the schema 3 client deadlines.

## Checks

- Node 22.22.3. `npm ci --ignore-scripts`, `npm run build`, and `npm test -- --test-reporter=spec`. 2,464 passed, 18 skipped, zero failures.
- `node --test backend/quality-gates/routeAcceptance.test.js` passed 10 of 10. `node backend/scripts/configure-research-app.js --check` and `git diff --check` passed.
- Swift parser check passed on changed files. The app and XCTest were unbuilt by request. No live acceptance requests were made.

## Owner verification

1. Confirm the effective model ID is exactly `gemini-3.8-flash` after trimming. Other IDs silently use the provider's thinking default for standalone intent. Grounded dynamic adapters require the exact supported ID. Check whether the public intent deadline was explicitly pinned to 15,000 ms and keep the intent lease at least one second longer than the chosen deadline. Confirm the lane's research protocol to interpret the number of Gemini calls.
2. After the quota resets, replay the functional acceptance prompts and record end-to-end latency, timeout rate, source coverage and quality fallback. In particular compare direct public-source reads on Google grounding redirect citations. Cross-host redirects stay disallowed, so unreadable pages remain unknown. Confirm coverage for lake wishes separately from the copy change.
3. Re-run Oberhof and Zermatt with Apple geocoding, then repeat identical Keswick requests. Verify the near-me request sends a zoned trip date and renders the same time in route detail. Run native Debug and Release builds and the affected tests before review for merge.

## Continuation

Fetch `codex/backend-latency-v1` and use its draft PR for review. The live V1 latency and functional acceptance gates remain open.

## Review follow-up, 2026-11-30

Two reviews (Claude Opus, Claude Sonnet). The quality-review phase limit is raised from 10 s to 15 s, because the go/no-go samples took 7.7–17.0 s and a 10 s cap would skip many reviews. Backend tests after the change: 2,464 passed, 18 skipped, 0 failed. Production env check (names only): `INTENT_GLOBAL_LEASE_TTL_SECONDS`, `INTENT_PROVIDER_TIMEOUT_MS` and `GOOGLE_MODEL` are not set in Vercel, so the 60 s lease, the new 24 s intent deadline and `gemini-3.8-flash` apply.
