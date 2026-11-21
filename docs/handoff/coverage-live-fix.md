# Stubai and Yosemite route coverage

- Branch `codex/coverage-live-fix`, based on `4e5178b5a55c74c9ad9832e3cf18f088f9e4f0ed` from freshly fetched `origin/main`.
- Backend implementation and offline checks complete. Draft for owner review. Live requests used in this work unit: 0.

## Findings and changes

- **Stubai.** The production diagnostic identifies the staged Gemini URL-read validation `page_result_invalid`. Missing query and attribution metadata are allowed in the URL-only stage. The error can come from an invalid read envelope, URL or status, a duplicate URL, or a URL outside the requested list. The historical diagnostic cannot identify the specific check. The fixture simulates an unrequested redirect and reproduces the original abort before map discovery. The backend now discards invalid web evidence and can finish from independent map records and GraphHopper. It marks the response `webResearchStatus: unavailable` and explains the evidence gap. Web-provenance validation stays strict. An explicit safety block, cancellation or hard budget can still stop planning. Private diagnostics now distinguish the read failure types without recording source URLs or provider text.
- **Yosemite.** The fixture measures 234 m and 835 m from the two entity coordinates to the router's snapped points and 83% repeated geometry. Wikidata waterfall results no longer suppress a bounded Overpass lookup when Geoapify has no mapped waterfall. The planner excludes measured misses from a bounded application-selected repair after an empty model turn, can use the remaining map search for other highlights, and subjects the alternative to the normal route, conditions and review checks. Exact place coordinates, the 100 m waypoint limit, the 0.45 backtracking limit, hard route constraints and named required stops retain their checks. A different highlight never substitutes as evidence of a waterfall visit. The API gives specific German or English messages for snap, backtracking and coverage outcomes.
- **Native compatibility.** The current iOS planning client requires a validated web envelope for its main request and at least one sourced stop for a loop. It maps HTTP 422 to local copy and does not display the backend's reason text. This backend-only draft keeps the sourced-stop requirement. Accepting a map-only result and displaying detailed API error copy in the app require a follow-up client change. The separate owner acceptance gate still requires verified web evidence.

## Checks

- Regression fixtures in `3867468` failed against the base. The final replay accepted 11 of 17 synthetic cases. Stubai accepted the mapped waterfall loop. Yosemite accepted a loop with mapped viewpoints and an unmet waterfall wish. With no alternate stops it returned `route_stops_unreachable`. Kyoto hike and Lisbon bike fixture outputs matched the base exactly.
- `cd backend && npm test` ran 2,420 tests with 2,402 passing, 18 guarded skips and zero failures. The backend syntax build passed. The independent route-acceptance checks passed 10/10, the outdoor quality harness passed 101/101, and the route-bench dry run passed 50/50.
- The four-request live runner and its request file were copied byte for byte from `5adad9e03c4d30e0968affb61f8e6961ef78ec6d` on `codex/coverage-live-check-before`. Its credential-free dry run validated all four requests.

## Owner verification after merge

Hosted provider availability, actual routed geometry and stops, latency, and phone behavior remain unverified. After the owner merges and automatic deployment finishes, resolve the production hostname `backend-zeta-amber-69.vercel.app` in Vercel. Verify the alias points to a Ready Git deployment for project `backend` from `Piro-git/WANDERFUL` on `main`. The Vercel deployment lookup by hostname with Git repository details shows the full source SHA. Set `COVERAGE_PRODUCTION_SHA` to that observed SHA. Stop if it differs from fresh `origin/main` or if the fix is missing from that commit. In a checkout at that verified commit, run once from the repository root.

```sh
git fetch origin main &&
coverage_main_sha="$(git rev-parse origin/main)" &&
test "$COVERAGE_PRODUCTION_SHA" = "$coverage_main_sha" &&
test "$(git rev-parse HEAD)" = "$coverage_main_sha" &&
node backend/evaluation/routeQualityBench/coverageLive.js \
  Configuration/PersonalTest.xcconfig \
  "${TMPDIR:-/tmp}/wanderful-coverage-live-${coverage_main_sha}" \
  "$coverage_main_sha"
```

The output directory must be new. The runner makes at most four owner-lane requests with one attempt per case. Check the two control cases alongside Stubai and Yosemite, including geometry provenance, mapped stops, and wish coverage.
