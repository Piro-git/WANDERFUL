# Task handoff — Wanderführer-Text (guide story)

- Task / branch: `claude/guide-story` (from `main` b8e3f8f, includes #4–#6), PR against `main`
- Status: ready for review (not merged, not deployed)
- Last writer: local Mac
- Goal: the route text reads like a personal hiking guide — stops in order with km
  and climbs between them, one sourced sentence per stop, mapped food, what stays
  open, short way and weather notes — without a single invented claim.

## Completed and decisions

- **`backend/src/dynamicResearch/guideStory.js`** (new):
  - `buildGuideFacts` builds a closed fact pack from the final measured route only:
    GraphHopper path (km along the 3D path, climb/descent per leg — the legs add up
    to GraphHopper's `ascend`, checked on the recorded Brocken route: 1063.8 m both),
    way names from instruction `street_name` (≥ 300 m per leg), U-turn instructions
    ("ein Stück auf demselben Weg zurück"), `road_class`/`surface`/`hike_rating`
    shares; OSM name, category, `ele`; Wikidata description and elevation (P2044,
    metres or feet only) with its URL; active official weather/fire/flood notices;
    the deterministic wish check's open items.
  - `deterministicGuideSections` → sections `start`, `stop`×n, `finish`, `food`,
    `open`, `hints` in the prompt language (de/en). German uses the category noun's
    article ("den Wasserfall Ilsefälle"), never a guessed gender. Caveat sentence fixed.
  - Destination name: optional request field `endLocationName`; otherwise a named
    mapped place ≤ 150 m from the measured path end; otherwise unnamed.
  - Optional model narration (`createGeminiGuideNarrator`) may reword only start,
    stop and finish sections. `verifyGuideNarration` rejects: any number not in the
    pack (exact formatted strings) or any number word; any capitalised word that is
    neither a pack name nor in a closed word list; views, safety, water, access,
    opening hours, weather, difficulty, beauty/sound adjectives, companions,
    transport; missing stop name/km or total; markup/URLs; wrong section count.
    Any failure → whole deterministic text. Open wishes, food and hints are always
    application text.
- **Planner**: guide built after media/conditions; `route.guide` added;
  `qualityReview.summary` is now the short guide (≤ 600 chars, ends with the
  caveat). Narration only when `deps.narrateGuide` exists, no call budget is
  attached (owner/personal lanes never spend a turn on it) and > 12 s remain; it is
  raced against an 8 s timer, so a narrator that ignores cancellation cannot hold
  the route. Composition enables it only with env `GUIDE_STORY_NARRATION=gemini`
  (default off — not live-tested, see below).
- **Wikidata facts** ride on the existing media enrichment (same coordinate-checked
  entity as the photo, same 3-place budget). Decision kept from earlier work: a
  place with a direct OSM Commons file skips Wikidata, so it gets no description.
- **OSM `ele`**: `mapped_elevation` fact from Overpass and Geoapify tags;
  `scripts/osm-places/transform.py` now keeps `ele` — the Supabase copy only carries
  it after the next OSM refresh.
- **Contract**: optional `endLocationName` (≤ 200, no markup). The iOS app does
  **not** send it yet: the live backend rejects unknown fields, so sending it before
  this backend is deployed would break planning. Next step after deploy.
- **iOS**: `RouteGuideStory` model (validated: language, narrator, kinds, stop IDs
  ⊂ route stops, ≤ 480 chars, no markup, known providers; malformed → dropped, route
  kept), persisted with saved routes, `RouteGuideStoryView` "Unterwegs / Along the
  way" card under "Deine Wünsche": numbered stop markers, start/finish symbols,
  open/notes as quieter caption text, source footnote. VoiceOver reads one element
  per step with its marker in words ("Stopp 1. …"); `@ScaledMetric` marker.

## Checks

- Backend `node scripts/run-tests.js`: 2229 tests, 9 failing — the same 9 test
  names as unchanged `main` b8e3f8f (2221 tests / 9 failing, measured first).
  `scripts/check-javascript.js`: 547 files, no failures.
  New `test/guideStory.test.js` (7) and one planner test in `wishCoverage.test.js`
  (narrator valid / throws / invents a number / unsafe claim / never answers →
  route kept, application text; budgeted lane never calls it). Fixture
  `test/fixtures/guideStory20261109.json`: recorded production answer Ilsenburg →
  Brocken (2026-11-09, coordinator run), recorded Wikidata entities, and a
  **synthetic** Yosemite path (live Yosemite still returns
  `research_no_acceptable_route`; its km/Hm/way names are test values).
- iOS (own simulator iPhone 16 Pro / iOS 26.5, deleted afterwards, serial runs):
  DynamicResearchPlanningClientTests, SavedRouteStoreTests, RouteLocalizedCopyTests,
  RoutePlanningEvidenceTests — 93/93; RouteWishCoverageUITests 2/2;
  RouteGuideStoryUITests 2/2, re-run after the accessibility-size layout fix (marker
  above the text at accessibility sizes; screenshot checked at XXXL). Full iOS suite
  not run. An earlier run failed only because the Mac disk was full.
- Not run: live planning (daily limit belongs to the coordinator), live Gemini
  narration (off by default), physical device.

## Remaining and next action

1. After merge/deploy: coordinator re-runs `harz-brocken-p2p`; check `route.guide`.
2. Then let iOS send `endLocationName` (request.endQuery) for point-to-point.
3. Decide on enabling `GUIDE_STORY_NARRATION=gemini` after a few live samples; the
   verifier is strict, so expect fallbacks in the private log only via tests today.
4. OSM refresh to load `ele` into the Supabase copy.

## Continuation

Fetch `claude/guide-story`, read this file and the PR before editing.
