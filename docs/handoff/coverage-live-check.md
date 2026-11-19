# Production coverage before PR #31

Four sequential schema-3 `web_and_map` route plans against the Vercel `backend` production alias. Each case uses one `POST /api/llm-plan-route` through the personal test lane. The run uses no intent, health, or separate place-provider requests. The previous attempt was blocked by missing access and made zero planning calls.

## BEFORE results

Run window **2026-11-19 22:57:16–23:00:22 UTC**. Production deployment `dpl_F5UFaL2pJcWofEJ9wHq2fFijL1Js` served `9ecd4b989a68c0642e11233ea73d8696e713d34a` from GitHub `main`. The alias pointed to the same deployment before and after the four calls, and the SHA matched GitHub `main` both times. PR #31 was still a draft at the start.

| Case | Production response | Start / end offset | Highlights, wishes and quality review |
| --- | --- | --- | --- |
| Stubai | HTTP 422 in 53.5 s. `research_budget_exhausted` — “Planning reached its request limit before a complete route could be checked.” | Not measurable | The body contains only the error. Geometry, highlights, wishes and quality review are unmeasurable. |
| Yosemite | HTTP 503 in 13.6 s. `research_unavailable` — “Outdoor research is temporarily unavailable.” | Not measurable | The body contains only the error and gives no underlying stage. Geometry, highlights, wishes and quality review are unmeasurable. |
| Kyoto | HTTP 200 in 56.1 s. GraphHopper returned 314 3D points, 3.67 km, 69 min, +252 m / −285 m. | 27.5 m / 21.0 m. Both pass. | Daimonji Hitoko was 3.2 m from the path. The wish check marked the viewpoint on-route. The application's `partial` review listed the same viewpoint as unchecked, contradicting the wish check. |
| Lisbon | HTTP 200 in 63.2 s. GraphHopper returned 90 3D points, 2.89 km, 14 min, +3 m / −2 m. | 19.9 m / 18.1 m. Both pass. | Miradouro do Pilar 7 was 15.9 m from the path and marked on-route. The quality model returned `complete` and explicitly left river views unchecked. |

Lisbon also returned a 2.04 km, 11 min, +2 m / −1 m GraphHopper alternative with the same endpoint offsets. It had geometry checks only. Its wish check reported passing Miradouro do Pilar 7 at 81 m.

**Calls and cost.** 4/4 planning calls, zero retries, transport failures or service quota errors. Stubai hit the work limit for that individual plan. Kyoto reported 6 model generations and 3 route calls. Lisbon reported 7 generations and 3 route calls. The two error bodies exposed no usage counts. No billed amounts or remaining quota were visible.

The [BEFORE summary](../route-quality/coverage-live-check/before/summary.json) includes the derived measurements. Redacted raw JSON is available for [Stubai](../route-quality/coverage-live-check/before/stubai-waterfall-loop.json), [Yosemite](../route-quality/coverage-live-check/before/yosemite-waterfall-loop.json), [Kyoto](../route-quality/coverage-live-check/before/kyoto-hike.json), and [Lisbon](../route-quality/coverage-live-check/before/lisbon-river-bike.json).

## Fixed requests

[requests.json](../route-quality/coverage-live-check/requests.json) preserves the exact wording and complete request bodies. The two loop cases reuse the November 6 guide benchmark bodies. The Kyoto and Lisbon cases reuse the wording from the coverage fixtures and supply fixed points for the places in the prompt. I chose reference points near the two Kyoto temple approaches and on the Lisbon waterfront near MAAT and Santo Amaro Dock. The Lisbon fixture's expected waterfall was omitted because the prompt asks for river views. [Kyoto City walking map](https://www.city.kyoto.lg.jp/sakyo/cmsfiles/contents/0000081/81247/sakyo-eng-back.pdf), [Port of Lisbon dock map](https://www.portodelisboa.pt/en/doca-de-santo-amaro).

| Case | Exact request |
| --- | --- |
| Stubai | 10 km Rundwanderung ab Neustift im Stubaital mit Wasserfall |
| Yosemite | About 10 km loop hike from Curry Village in Yosemite to see waterfalls |
| Kyoto | Walk from Ginkaku-ji to Nanzen-ji in Kyoto with a viewpoint |
| Lisbon | Ride from Belém to Alcântara in Lisbon with river views |

The planning endpoint expects pre-resolved coordinates. Live prompt geocoding and intent parsing are unmeasured in all four cases. For a returned route, the 100 m check compares the first and last path coordinates to the supplied points. For a loop, both are compared to its start. The highlight check measures the nearest route segment to the supplied mapped point and records the backend's routed target separately. That evidence can establish proximity, while current access, visibility and an actual visit remain unmeasured.

## Repeat after PR #31 is deployed

From this branch's repository root, with Node 22 and the approved ignored `Configuration/PersonalTest.xcconfig` readable, use the same request file and client. First confirm PR #31 is merged, then confirm the alias resolves to a ready GitHub production deployment of the freshly fetched `main`. Stop if the SHAs differ.

```sh
set -e
set -o pipefail
test "$(gh pr view 31 --repo Piro-git/WANDERFUL --json state --jq .state)" = MERGED
git fetch origin main
coverage_main=$(git rev-parse origin/main)
coverage_deployment=$(npx --yes vercel@latest inspect https://backend-zeta-amber-69.vercel.app --non-interactive --json |
  jq -er 'select(.name == "backend" and .target == "production" and .readyState == "READY" and (.aliases | contains(["backend-zeta-amber-69.vercel.app"]))) | .id')
coverage_sha=$(npx --yes vercel@latest api "/v13/deployments/$coverage_deployment" --method GET --non-interactive |
  jq -er 'select(.target == "production" and .readyState == "READY" and .gitSource.type == "github" and .gitSource.ref == "main" and .meta.githubCommitOrg == "Piro-git" and .meta.githubCommitRepo == "WANDERFUL" and .gitSource.sha == .meta.githubCommitSha) | .gitSource.sha')
test "$coverage_sha" = "$coverage_main"
node backend/evaluation/routeQualityBench/coverageLive.js Configuration/PersonalTest.xcconfig docs/route-quality/coverage-live-check/after "$coverage_sha"
```

Verify the alias still resolves to the same deployment ID after the run. The runner writes one redacted JSON response per attempted case and a summary in a new output directory. It stops at the first quota or authorization rejection and makes no retries. The backend's HTTP 422 `research_budget_exhausted` is a per-plan work limit. An HTTP 429 or an explicit rate or quota error indicates a service limit for this comparison. Provider call counts, when present, measure work in one response. They give no billed amount.

Offline checks passed. The four request bodies and the existing 50-case bench dry run validated, 11 owner-lane and route-bench tests passed, and the backend build syntax-checked 572 files. Mocked responses exercised route measurements, redaction, transport accounting, and stopping on quota or authorization rejection.
