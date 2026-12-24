# Hiking routing Phase 28 — adaptive automatic loops

Branch `codex/hiking-routing-phase28` continues Phase 27 at 271b9fa with main 4cabc8b incorporated. Backend draft. No deployment, configuration or database changes.

## Decisions

- Use the same optional trail topology from checked archive tiles, local snapshots and live or cached Overpass data. Never combine separate sources. Prefer pairs in the connected component of the nearest mapped node within 100 m of the anchor. Keep geometry-only candidates for missing connections. No place allowlist or country-specific tuning.
- For automatic hiking loops, adapt the next proposed perimeter after a measured distance rejection or an accepted miss over 15%. Scale by target divided by measured distance, clamped to 0.70–1.25. Prefer different turns after a rejected route and a wider angle for repeated paths. This is a geometric hint, not proof of distinct trail access.
- If an accepted automatic woodland loop has over 20% repeated path and its optional comparison fails a relevant route check, allow a third proposal within existing time and call limits. Retain the accepted route on failure. Keep the two reserved correction calls. No change to hard limits, accepted distance range, named stops or provider routing.

- For two accepted woodland loops, allow a loss of one of 24 samples only if at least half the new samples indicate woodland, distance fit improves, reverse overlap drops by at least 500 m and 15% of the original distance, and both routes have way and surface evidence. This applies when the feature and wish lists contain only forest and no avoidance is set. Cap additional plausible pavement at 20% of the saved overlap and 500 m. Other comparison guards remain. These are provisional selection heuristics, not an assurance of outdoor quality.

## Public trial

Same fixed starts, 5 km forest request and source dates as Phase 27. Live Geoapify routing inside the backend planner with offline discovery, local OSM forest estimates and an unavailable public map service. No Gemini, production or device tests. A displayed result here means an accepted geometry only.

- Lüneburg repeated the 4,402 m route, zero reverse overlap, 20/24 woodland hits. The second proposal failed at 49.4% overlap.
- Harz repeated the 4,025 m route, 1,510 m reverse overlap, 9/24 woodland hits. Two adapted alternatives failed at 65.8% and 65.0% overlap.
- Luxembourg initially accepted a connected pair with 6,454 m, 2,209 m reverse overlap and 13/24 woodland hits. Two alternatives failed at 62.3% and 77.6%. After adding size feedback for accepted misses, replayed the primary and measured two fresh candidates. One retraced nearly the entire route. The last was 5,674 m with no measured retracing, 12/24 hits and 36.4–43.3% paved versus 32.2% on the original. The old ranking kept the first option. Updated ranking selected the last on replay. A documented street stretch of about 965 m remains.
- Saxon Switzerland now accepted 6,080 m with 571 m reverse overlap, 22/24 hits and 279 m ascent. The second proposal failed at 98.6% overlap. Distance still exceeds the target by 21.6%.

All 12 authorized routing calls returned HTTP 200, including the two earlier Luxembourg comparisons. The final replay used 10 measured responses and verified waypoint IDs. The ranking correction was informed by this sample. Four accepted starts compared with two previously does not demonstrate global quality. Harz remains weak. The live sample is European and used local archives. Geographic tests outside Europe and online lookup tests used synthetic data. Next validate unseen starts with independent data, checking especially for unavoidable approaches and poor distance fits. No raw tracks, snapshots or keys committed.

[Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) via [Geofabrik](https://download.geofabrik.de/).

## Checks

Node 22.22.3 build checked 618 files. 114 focused tests, 10 acceptance tests and research configuration passed. Final full suite 2,743 passed, 18 skipped, one historical committed-range whitespace failure. Its git diff output was identical on origin/main and Phase 27. Staged diff clean. No full main rerun or iOS build for this backend draft.
