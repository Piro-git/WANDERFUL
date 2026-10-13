# Route selection and bounded diagnostics — offline review

This change addresses selection overhead and missing failure evidence. It does not change any live SQL, grants, provider allowance, deployment, domain, phone activation or native source. GraphHopper remains the geometry authority. The 100 m dynamic waypoint approach check, 0.45 loop backtracking threshold, hard constraints, three intermediate stops, 120 s acceptance target and 150 s backend timer are unchanged.

## Behavior

- When validated structured preferences contain explicit mapped categories and a target distance, perform the existing bounded category lookup before the first selection turn. Do not infer categories from prompt substrings or a preferred region. Unknown categories and absent distances preserve model-led discovery. `water` selects mapped lake/waterfall categories; it does not establish drinking water or accessibility. All preferences and the original request remain available to the model.
- Forward complete registered evidence, provenance and limitations, then inspect access with the existing mechanism. A model can immediately route registered IDs or resolve an important missing named highlight. No model finish turn is added.
- Reserve the existing search and tool budgets before the early lookup. Only identical radius and normalized category set reuse its records. A smaller radius or category subset performs a real lookup within the existing limits: the capped Overpass result is not a completeness certificate.
- Supply at most 12 candidate rows and 66 pair distances as an auxiliary spatial table. Other complete candidate records remain available. Source-POI bearings, distances and a two-stop chord lower bound describe a selection possibility, not a real path, safety, a visited POI or a ranking. Documented entrances may differ from POI locations. Collinearity never rejects candidates, and explicitly requested named highlights remain important.
- Record bounded waypoint failure evidence: index/count, start/end/stop role, source-to-snap/snap-to-path/source-to-path measurement, distance and threshold. Source and snap approach failures remain distinct. The final stricter 100 m dynamic check also carries this evidence. Ordering-only failures do not acquire an invented distance or POI identity.
- Record per-selection-turn duration through the existing two closed diagnostic projections. No place IDs, ordered place history, prompts, coordinates or provider bodies are added to logs or public route payloads.

## Offline verification

The focused suite covers dynamic search/routing, source evidence, access and entrances, point-to-point behavior, quality, images, backtracking, intent/orchestration and closed diagnostics. New regressions specifically cover complete evidence in the first turn; missing-category fallback; mixed categories; important missing named targets; exact-query reuse; capped broad searches followed by narrower radius/category queries; unchanged budgets; caller abort and the existing timeout during the newly early lookup; endpoint/intermediate waypoint roles; and collinear highlights routed over a distinct return path.

An instrumented planner fixture traverses actual geometry validation, source reconciliation, current-information and quality stages, media and image HEAD validation. Its injected phase costs total 63,600 ms; this is a synthetic timing exercise, not a prediction. It uses one selection turn, seven planner generations, one mapped search, three current-information generations, one quality review and three images. The fixture explicitly keeps unverified access as an unmet wish.

The disposable PostgreSQL suite runs the real operator composition with synthetic HTTP and verifies counters, replay/concurrency guards, historical rows and dormant phone state. Its new `prefetched_complete` case requires eight Google and two GraphHopper requests including intent/geocoding, one selection turn, a quality review and three image HEAD checks. Existing fixture cases retain their old, deliberately scripted search turn to cover clients/models that still request it, as well as revisions and budget exhaustion. This demonstrates the available saved steering turn; it does not guarantee that a live model will always use it.

## Remaining latency question — separate work

The earlier live failure spent 49.420 s in web research and 58.961 s in four selection turns before current-information, quality or media ran. A route was geometrically rejected, and the independent 120 s acceptance criterion also failed. Current code allows 150 s in the planner; the native Schema 3 request sets 160 s. No timer malfunction is claimed.

This patch does not invent a time reserve, change these timers, parallelize source reads or introduce an asynchronous architecture. Turn-level timings now allow attribution of actual selection costs. A further bounded timing change would need:

1. An explicit absolute deadline for the existing plan-plus-photo acceptance interval, propagated to each adapter and paid dispatch, without silently changing whether intent/geocoding are included.
2. Evidence-based budgets for source search/read, selection/routing and the required final phases. Reserving call counts alone does not reserve elapsed time. Current worst-case sequential HTTP maxima cannot all fit within 120 s.
3. Offline replay of observed timings plus slow/abort-ignoring adapters; ensure no paid work begins after its reservation/deadline. A clean early failure proves containment, not faster success.
4. Separate review of any source-read parallelism: preserve each pre-IO source reservation, redirect/SSRF validation, cancellation and final evidence reconciliation; no parallelism is included here.
5. A new independently approved live measurement only after code review. No sub-120 s success rate or live route-quality improvement is established by this offline patch.

No new live-action package is created by this document.
