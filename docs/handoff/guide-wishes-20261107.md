# Task handoff — Wünsche verstehen & ehrlich zurückmelden

- Task / branch: `claude/guide-wishes` (Agent 1 of the three parallel guide agents), PR against `main`
- Status: ready for review (not merged, not deployed)
- Last writer: local Mac; handed off to the coordinator thread
- Goal: what the user wants to see is understood as structured kinds, lands on the
  measured route when it is mapped and fits, and the user is told plainly what is met
  and what is not — like a hiking guide, without invented places or claims.

## Completed and decisions

- **Shared kinds** `WISH_KINDS` in `backend/src/intentSchema.js` (13 day-highlight kinds;
  overnight kinds stay with route stays). Intent schema + prompt add
  `understanding.wishKinds` and `understanding.namedTrails`; a conservative regex net adds
  unambiguous kinds (Wasserfall, Einkehr, Burgruine, Höhle …) and skips words that are
  also place names or verbs (Essen, Baden, see, spring). Trail names must appear in the
  prompt (same grounding as locations) and are never also must-visit places.
- **Request contract** (`contract.js`): both fields optional, so older apps stay valid.
- **iOS** sends `desiredFeatures`/`avoidFeatures` as rawValues (`viewpoint`, not `Views`) and
  forwards `wishKinds`/`namedTrails` only when the intent step returned them.
- **Wish check** (`backend/src/dynamicResearch/wishCoverage.js`): per wished kind,
  must-visit name and named trail → `on_route` (stop or passed within 100 m, km along the
  measured path) / `not_on_route` (mapped candidate + reason: outside the size frame,
  not reached on paths, access excluded, not included) / `not_found` (searched, nothing
  mapped; or no unique / no name match) / `not_checked` (not searched, source down, trail).
- **Wish guarantee**: when a wished kind is mapped near an accepted route but not on it,
  the application itself measures one repair with the closest fitting candidate inserted
  (cheapest straight-line position, at most three stops, required stops kept). Same
  router, route budget, deadline and local-condition checks; no extra Gemini turn. If the
  repair is not accepted, the first accepted route is kept and the reason is disclosed.
  Decided against sending the route back to the model: a failed second attempt would lose
  an already accepted route and costs a paid turn of the 10/day research budget.
- **Honest result**: `route.wishCoverage` (structured) and `qualityReview.summary` =
  deterministic guide text in the prompt's language (names, categories, measured km/m
  only). `remainingWishes` lists open wishes in the same words; the generic English line
  is gone. An unmet explicit wish turns a reviewer "complete" into "partial".
- **Coordinator finding 1 (route lost by the reviewer)**: any reviewer failure (no
  function call, invalid shape, unsupported assurance, provider error) and a late
  "revise" at the final review now deliver the measured route with the application's own
  assessment (`qualityReview.reviewedBy: "application"`). Cancellation and the overall
  deadline still stop planning. A valid "reject" still rejects. Private log field
  `diagnosticQualityFallback` (closed set). The owner-campaign call-budget path for a
  late revise is unchanged.
- **Coordinator finding 2 (unresolvable must-visit place)**: no hard stop any more. The
  planner is told the destination is unconfirmed, plans the rest, and the result lists it
  as "nicht eindeutig gefunden" / "nicht gefunden" and is "partial". Reason: a guide says
  "den Wilseder Berg finde ich auf der Karte nicht eindeutig — hier ist die Runde mit
  Aussicht"; a bare error gives the user nothing, and a clarification dialog would need a
  new multi-turn flow. If nothing can be planned afterwards, the plain
  `required_place_unresolved` reason remains. The ambiguity itself is Agent 2's fix.
- **iOS**: `RouteWishCoverage` model (validated against the route: stop IDs, km within
  length; malformed → dropped, route stays usable), persisted with saved routes, and a
  calm "Deine Wünsche / Your wishes" card in `RouteDetailView` (✓ / – by symbol shape and
  words, VoiceOver row labels, Dynamic Type). The stop category allow-list accepts the
  new shared kinds.
- Files of other agents touched minimally: `ownerAccess/privatePlanningDiagnostics.js`
  (one closed-set diagnostic field). No change to `selectionHints.js`, `places.js`,
  `placeSources.js`, `composition.js` or the `search_places` tool enum.

## Checks

- Backend `npm test`: 2187 tests, 10 failing — exactly the same 10 as unchanged `main`
  measured first (the task note said 9; one staging-readiness test is time-dependent).
  New `test/wishCoverage.test.js` 10/10. Tests that pinned the old behaviour (hard fail
  on unresolved must-visit, reviewer failure = no route, English summary) were updated
  to the new, intended behaviour.
- iOS (own simulator, iPhone 16 / iOS 26.5): 188 tests across client, intent, copy,
  saved-route, planner, outdoor-planning and evidence UI suites, 186 passed, including
  the new `RouteWishCoverageUITests` (German, English at XXXL). Two failures:
  `OutdoorAdventurePlanningClientTests.testResearchLedCallerConsumesBackendGeneratedSyntheticFixture`
  fails identically on unchanged `main` (pre-existing, legacy V1 client fixture);
  `DynamicEvidenceUITests` packing tests are flaky here: across three branch runs the
  packing-controls test failed twice (menu tap, packed state after tap) and passed once,
  and the restart test failed once on the packed state; it passed once on `main`. The
  preparation view uses no code from this change; treat as pre-existing timing flakiness
  to confirm on another run.
- Not run: live planning against production (coordinator does it after merge), Postgres
  integration tests (no database locally), physical device.

## Remaining and next action

- After merge: live check with the guide benchmark (`scripts/eval/guide_benchmark.py`),
  especially "Ilsenburg → Brocken mit Wasserfall" and "Undeloh / Wilseder Berg".
- Agent 2 must read `understanding.wishKinds` in `initialPlaceSearch` and add the new
  kinds to the place source and the `search_places` tool enum; until then new kinds report
  "nicht geprüft". Already installed app versions reject stops with the new categories —
  only the new iOS build accepts them.
- Named trails are only reported as "not checked"; GraphHopper geometry carries no
  route relations.

## Continuation

Fetch `claude/guide-wishes`, read this file and the PR before editing. `main` does not
include this work until the PR is merged.
