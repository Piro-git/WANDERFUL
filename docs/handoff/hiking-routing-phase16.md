# Hiking phase 16 — bypassing long street stretches, 2026-12-20

Branch `codex/hiking-routing-phase16` continues Phase 15 a5fa56b with main 4cabc8b included. Backend only. No merge or deployment.

- Multi-day hiking now locates the longest documented continuous street run through partial way data. Unknown edges break a proven run and extend a possible run. Reuse the optional regional OSM junction archive for one sourced fork near the run, including during a public access outage when no forest evidence is needed.
- Keep existing stop, route, time and access limits. If all three primary slots are occupied, a flexible compact alternative may use a free slot for a fork under the same variant limits. Skip that extra attempt for forest requests and carried approaches. The trial must pass stop, wish, area, notice, overlap and effort checks.
- Compare conservative intervals. For street-only classifications, allow independent evidence from fully classified surfaces only with at least 500 m and two percentage points less pavement, a 500 m shorter documented street run and no increase in known street metres. Unclassified ways can still be streets. No forest, access or trail claim follows.

## Live trial and limits

Three public three-day Harz prompts as in Phase 15, using fixed test endpoints in Ilsenburg and Thale, schema 3 multi-day marker, local Phase 9/10 archives, Gemini parsing and selection and Geoapify places and hiking routes. Direct planner harness with restricted fetch. No iOS, MapKit, external Overpass, web, deployment or billing check. Nine Gemini requests including one parse repeated after a local request mapping failure. Eight places and eight routing requests. The harness capped Gemini calls before the final review. No paid upgrade.

- Open trip 40.715 km, compact 36.260 km. Brocken 59.860 km, compact 51.221 km. Brocken with viewpoint 60.403 km, compact 53.910 km, both requirements marked on route on the primary.
- Every primary already used all three stops. The adapter returned only street classes and gaps. No live bypass was demonstrated. Endpoints and model choices can differ from Phase 15. These observations motivated the compact retry and surface comparison, tested offline only. Next validate those final changes with the archive enabled on real routes before rollout. [Powered by Geoapify](https://www.geoapify.com/) · © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

## Checks

Node 22.22.3 locked install and build passed. 78 targeted tests and 10 acceptance tests passed. Research configuration passed. Full backend 2,708 passed, 18 skipped, one historical stagingPhase1V2DiffCheckEvidence failure also seen on the identical main revision in Phase 15. No fresh main suite in this draft. Repeat both before merge.
