# Route shape choice, nature-first loops, off-topic photos — 2026-11-04

Branch `claude/route-3d-preview`, merged to `main` (backend deploys from `main`).

## Why

Phone test: "von Ilseburg zum Brocken" came back as a loop; a route photo showed an
industrial hall (Commons "Thyssenkrupp Dynamic Components … GmbH"); loops often ran
along streets through town.

## What changed

- **Home:** `RouteShapeChoice` in the hero — Rundtour / Strecke / Mehrtägig. Optional;
  tapping the selected one clears it and the prompt decides again. Stored as
  `PlannerViewModel.routeTypeChoice`; example ideas set it to their own type.
- **Planner:** `PlannerViewModel.applying(_:to:)` overrides the parsed route type. A loop
  drops the destination; a route with a destination recovers a missing one from the
  local `RoutePromptParser` ("… zum Brocken"), else validation asks for it.
- **Multi-day:** the research contract only knows loop / point-to-point. A multi-day
  choice travels as point-to-point; `researchPrompt` names the tour so the existing
  stays search (`wantsRouteStays`) runs. No stage splitting.
- **Photos:** `WikimediaCommonsNearbyPhotoSearch.isOffTopic(title:)` drops company,
  industrial, infrastructure, church-interior/object-detail and signboard titles.
- **Backend loops:** `measuredStreetShare` (length share on street road classes from
  GraphHopper `road_class` details; null if incomplete). For hiking/trail-running loops
  with shaping targets, an accepted circuit above 40 % streets is kept as fallback while
  a distinct circuit is tried; the least street-bound accepted circuit is returned. An
  accepted route is never lost. Planner instruction now prefers natural highlights and
  stops away from built-up areas.

## Limits

- The GraphHopper free package offers only car/bike/foot and rejects custom models
  (flexible mode), so roads cannot be down-weighted in routing itself; preference works
  by choosing among real measured candidates.
- Extra circuit attempts use the existing route budget (max 3), only when the first is
  street-heavy. Point-to-point has a single candidate; only the planner guidance applies.

## Checks

- Backend: `node --test test/circuitRouting.test.js` 11/11. Full suite with deps: 9
  failures, identical to the unchanged baseline (pre-existing).
- iOS: RouteShapeChoiceTests, WikimediaCommonsNearbyPhotoSearchTests,
  DynamicResearchPlanningClientTests, IntentUnderstandingTests — 52/52.
