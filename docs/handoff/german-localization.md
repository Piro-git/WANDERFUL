# German localization

Goal: German and English throughout the app, selected during onboarding and in Profile. Branch starts from origin/main 5a526e3; no production changes.

## Inventory and sequence (source audit; not a visual acceptance test)

- Language selection and Profile language preference: implemented; selection persists and injects SwiftUI locale. The selection button now reflects the pending choice.
- Onboarding: partially translated in this checkpoint. Page headings, descriptions, choices, trust text, German recap and “so far” summaries are localized. A simulator UI test covers the welcome, activity, distance and summary path in German. Inspect the remaining steps and accessibility in both languages; external onboarding requires separate review.
- Home and planning: composer headings, voice-input states/permission messages, common clarification questions, location-choice labels and fixed recovery titles/messages have German copy. Simulator UI tests cover composer in both languages, German no-route recovery and missing-start clarification. Remaining: dynamic regional/research questions, provider errors, route examples, all voice states and accessibility; preserve user-entered places and prompts.
- Route suggestions, detail, guidance, research and weather: partially localized; weather has its own translated catalog. Audit dynamic copy, provider instructions and stored routes; provider text may remain in its original language. Verify safety wording and units.
- Saved routes: empty, loading, unavailable and cleanup dialog copy localized; data-model recovery/errors and populated routes need review. Profile: the Trail Profile summary/editor now localizes dynamic activity, route-shape and preference labels, duration ranges and validation messages. Focused simulator UI tests cover the editor and populated summary in German and English; further accessibility and full Profile walkthroughs remain. Preparation, account, premium and AI edit: partial coverage; dynamic strings and newer screens need a walkthrough. Some account, premium and AI edit strings were added.
- System prompts, external Superwall screens and provider content require separate verification; don't claim they follow app language without checking their configuration.

Catalog presence is not proof of screen coverage: SwiftUI `Text(String)` displays a verbatim value and interpolated/model-generated text needs explicit handling. Prioritize onboarding completion, then home/planning, route flows, and remaining tabs. Add focused language-switch tests and simulator walkthroughs for both languages at each stage.

## Checks and next action

Simulator app build passed. German onboarding UI test passed; language selector and saved-empty UI tests passed. The first UI-test attempt failed due to disk space; a retry passed. Trail Profile editor and populated summary UI tests passed in German and English. Composer, no-route recovery and missing-start clarification UI tests passed. Next audit dynamic regional clarification and route suggestion/detail flows. Update this inventory with verified results. Avoid translating user data or inventing route facts.

## Plan and status, 2026-11-14 (source audit; not visual acceptance)

Measured: the String Catalog holds 605 keys, all with German entries except the brand-free source key “Die App auf Deutsch nutzen”, which is pending. A scan of `TrailMind/Views` found 147 visible literals that never reach the catalog and therefore stay English in German mode (brand “Wanderful/WANDERFUL” is intentionally excluded). This batch added 13 catalog entries for direct SwiftUI literals (Premium legal links, research source links, route conditions, guidance location notice and progress label, Check-for picker).

Remaining work, in order:

1. Route guidance alerts and waiting copy: `RouteGuidanceView` (11). Titles and messages are passed as `String` and need a catalog-backed helper, not direct `Text`.
2. Route detail: `RouteDetailView` (5), including the applied/requested-only and paths/tracks rows.
3. Premium paywall principles and profile destination rows: `PremiumPaywallView` (3), `ProfilePreferencesView` (10), `HikingProfileViews` distance labels (3). These are `String` parameters of local structs.
4. Trail profile and About content: `TrailMindAboutContent` (24), an array of `String` items shown verbatim.
5. Research presentation: `ResearchRoutePresentation` (65) and `ResearchPresentationViews` (23). These are model-generated status labels and warnings returned as `String`; they need a typed mapping (like `RouteLocalizedCopy`), not catalog keys alone. Provider text stays in its source language.

Not covered by this scan: interpolated strings, planner and provider error messages, Superwall and system prompts, and newer Preparation and AI-edit copy. Verify each with a German simulator walkthrough before claiming it translated.

Checks: `xcodebuild build` for the simulator succeeded after the catalog edit. Focused unit tests (`LocationResolutionTests`, `RouteLocalizedCopyTests`) passed on the checkpoint commit before this batch.

## Batch 2, 2026-11-14

Route guidance alerts and status banners (`RouteGuidanceView`) and the route-detail shaping and fact rows (`RouteDetailView`) now take `LocalizedStringKey`, so the String Catalog translates them in the injected app locale. The off-route banner keeps its distance as a `%@` placeholder. 17 catalog entries were added. `testGuidanceAndDetailCopyResolvesInGermanCatalog` checks the compiled `de` bundle. The app builds and that test passes. Not yet walked through in the simulator. Next: Premium paywall principles and profile rows (batch 3).

## Batch 3, 2026-11-14

Premium paywall principles and legal links, the Profile privacy and help destinations, and the About content (capabilities, data use, planning boundaries, help, credits) now render through `LocalizedStringKey`. 76 catalog entries were added. Speech and voice disclosures are concatenated at runtime, so their catalog keys are the full combined sentences. The German catalog test covers one principle and the combined speech sentence; the app builds and the test passes. Not yet walked through in the simulator.

Still open: Premium status and purchase messages (“Premium access is active”, “App Store billing needs attention”, restore results), and the research presentation (`ResearchRoutePresentation`, `ResearchPresentationViews`). The Premium status copy is rendered from typed state and needs a check of its render path first.

## Batch 4, 2026-11-14

Premium status, restore results, accessibility hints and storefront error messages now render through `LocalizedStringKey` (24 entries). Research copy: `ResearchPresentationLocalizer` runs after `ResearchPresentationProjector` (call sites in `PlanningViews`), only for German. Fixed sentences come from the catalog (84 entries); interpolated sentences (counts, category lists, distance/duration differences, approach explanations, unreached-highlight limitations) use explicit templates; provider-written place names and unknown sentences stay unchanged. The projector and its English tests are untouched. View-level research headers, show-all toggle, expanded/collapsed value and accessibility labels were also localized. Tests added in `ResearchRoutePresentationTests`; related unit suites pass. Not yet walked through in the simulator (a German UI test over a researched route is the next check).

Known limits: a new projector sentence is shown in English until a catalog entry or template is added; the premium status path and error text from system errors (`localizedDescription`) are not translated; planner/provider errors and Superwall copy remain unverified.

## Batch 5 and simulator walkthrough, 2026-11-14

Planner and routing error messages (`PlannerViewModel.userMessage`, `OutdoorAdventurePlanningClientFailure`, the research-unavailable notice) now translate through `PlanningLocalizedCopy` (36 catalog entries). It also handles the appended “No extra route search was started.” sentence and keeps the user's quoted place verbatim in the two place messages. `testPlannerMessagesTranslateAndKeepTheUsersPlaceVerbatim` covers it.

Simulator (iPhone 17 Pro) UI tests that pass in German: onboarding choices and summary, composer labels, missing-start clarification, no-route recovery, and the new `testGermanRouteGuidanceCompletionAndOffRouteUseGermanCopy` (guidance completion and off-route warning render German and not English). This verifies batch 2 on a real screen.

Not verifiable here: the research scenarios (`testResearchComplete…` and the example-chip flows in `core`) fail in this environment in English too, with “AI route understanding is unavailable”; the same English test also fails in the base-commit worktree `ios-launch-test-clearance` (that worktree has unrelated uncommitted edits, so it is not a clean baseline). The German research screens (batch 4) are therefore covered by unit tests only, not by a UI walkthrough. Find why those scenarios fail before relying on them.

Observed gap: example chips in German still send an English prompt (“Plan a 15 km hiking loop around Ilsenburg”), and the “Your request” echo shows it. Decide whether examples should send German text.

## Batch 6: research UI scenarios fixed and verified in German, 2026-11-14

Cause of the failing research scenarios: `UITestIntentParsingProvider` reported `.localRuleBased`, but research-guided planning only accepts a remote-AI reading and otherwise throws `PlannerIssue.remoteIntentUnavailable` ("AI route understanding is unavailable…"). The provider now takes its `parserSource` from the scenario (`.remoteAI` for the four research scenarios, `.localRuleBased` elsewhere). That was the only product-independent cause; the fixture had drifted behind the planner.

Two English research tests also had stale expectations and were corrected, not the app: the highlight label is now "Route approaches this researched location", and the fallback notice sits behind the collapsed "Planning notes" disclosure, which the test now expands. All four English research tests pass.

New `testGermanResearchDetailShowsGermanFitLimitationsAndSafetyCopy` walks the partial research scenario in German (card label, fit reasons, limitations, show-all, safety note, save button) and passes. This verifies batch 4 on a real screen.

Gaps found by that walkthrough and fixed (18 catalog entries): safety notes render through `LocalizedStringKey` (the two GraphHopper notes every real route carries, the mock-route notes, the fixture note), and the save/remove accessibility label.

Decision: example chips keep sending English prompts in German mode. A user who types English in German mode gets an English result; no extra translation of the prompt echo is planned.

Remaining: accessibility and the remaining onboarding steps in both languages, Superwall copy, the pending catalog key "Die App auf Deutsch nutzen", a German walkthrough of Profile, Premium and About, and inline `isGerman ? … : …` ternaries (for example "Planungshinweise") that bypass the catalog.

## Full UI suite failures investigated, 2026-11-14

The full `TrailMindCriticalPathUITests` run had 6 of 47 failures. Four failed on the pre-change commit `f83a870` as well; none came from the localization work.

- App Store visual QA (4 tests): stale test paths after the Trail Buddy redesign (`4793b0d`). Route detail hides the tab bar by design, so the shared visual path now returns via "Your routes" before selecting Profile (the pattern the redesign already used in two other tests). At accessibility XXXL the result card starts below the visible area, so `openRoute` and `openPointToPointRoute` now scroll it into view before tapping. The XXXL profile needs about 24 swipes to reach Privacy and data, so the limit rose from 20 to 32. All four pass. No assertion was removed.
- Premium (2 tests: `testPremiumAppearsOnlyAfterVerifiedRouteAndHasRequiredControls`, `testPremiumPaywallRemainsReachableAtAccessibilityXXXL`): environment. The local StoreKit catalog is not exposed in this `xcodebuild` environment; `StoreKitCatalogTests.testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions` fails with "StoreKit runtime gate failed: the bundled catalog was not exposed." even with an explicit `SKTestSession`. Without products `canOfferPremium` is false, so the invitation is correctly absent. This matches the open StoreKit gate recorded on 2026-09-26 (`docs/release/iphone-20260926/ACCEPTANCE.md`). Not changed; needs an Xcode-IDE run or a device/Sandbox check.

## Batch 7: Profile, Saved and About walkthrough in German, 2026-11-15

A German simulator walkthrough of Saved, Profile, Privacy & data and Help & safety showed the visible copy was German except for:

- The Data & privacy footer (`TrailMindAboutContent.dataFlowFooter`), rendered from a `String`.
- The destination page titles (`navigationTitle(title)` with a `String`).
- VoiceOver labels and hints built as `"\(title). \(detail)"`: they inserted the English source strings, so VoiceOver read English in German mode for every information, destination, credit and external-link row. They now interpolate localized `Text` values.

Gaps found in code during the same pass: the Route Guidance metrics ("Remaining", "Est. time", "Progress") and the surface legend ("Unpaved", "Paved", "Unknown") took `String` labels and were visibly English; both now take `LocalizedStringKey`. The `factRow` VoiceOver label interpolated a `LocalizedStringKey` into a string literal since batch 2; it now uses `Text`. 8 catalog entries were added.

Tests: `testGermanProfileRowsSpeakGermanToVoiceOver` (UI) and `testSafetyNotesAndRouteLabelsResolveInGermanCatalog` (unit) pass, and the German guidance UI test still passes.

Still open: Superwall copy, the remaining onboarding steps and accessibility in both languages, and inline `isGerman ? … : …` ternaries that bypass the catalog. The paywall itself cannot be walked here because StoreKit products do not load under `xcodebuild`.

## Batch 8: onboarding walkthrough in German, 2026-11-15

A German simulator walkthrough of the full onboarding path (welcome, activity, comfort, route shape, avoidances, interests, planning limits, recap, Home) found no English: visible copy, VoiceOver labels and values ("Ausgewählt", "Nicht gewünscht", "2 von 8", "Vorheriger Schritt") and the recap rows are German. `testGermanOnboardingShowsLocalizedChoicesAndSummary` now also checks the selection value and the back label.

Not walked in the UI: the language-selection screen and the unreadable-profile recovery view (they only appear in the production root, not in the UI-test composition); all their keys are in the catalog. "Die App auf Deutsch nutzen" is a German source key with an English translation by design, not a missing entry.

Copy issue in both languages (not translation): `comfortSubtitle` maps both 10–15 km and 15–25 km to "A steady day with time to look around" because `case ...25` covers both. Left unchanged pending a copy decision.

Superwall (read-only dashboard check): placement `personal_route_preview` and its audience are disabled, and both Wanderful paywalls are unpublished drafts, so no Superwall paywall is live. The app configures Superwall without passing the in-app language, so once enabled, Superwall will choose the paywall language from the device locale, not from the language chosen in Wanderful. Decide before enabling it.

## Batch 9: comfort subtitles and inline language switches, 2026-11-15

Comfort subtitles: `comfortSubtitle` used fixed kilometre thresholds while the options depend on the activity, so hiking 10–15/15–25 km and biking 25–50/50–100 km each shared one subtitle (in both languages). It now picks the subtitle by the option's tier within the activity's list (shorter, steady, longer; compact, half-day, fuller). No new copy. The German onboarding test checks that 15–25 km reads "Ein längerer Tag, wenn Route und Bedingungen passen"; the English onboarding and Dynamic Type tests pass.

Inline language switches: 76 `isGerman ? … : …` ternaries and 28 `copy.text(en, de)` pairs (101 pairs in total). All derive from the app language (`languageController.language`, or the injected locale in onboarding) and every German branch is German. Decision: keep them; moving them into the String Catalog would be a refactor without user-visible gain. Minor wording drift noted only: Home uses "Distanz"/"Anstieg" while route cards use "Strecke"/"Aufstieg", and "Nahe der Route" sits beside "In der Nähe der Route".

## Production-root language-selection test, 2026-11-18

PR #22 was still open and not in origin/main when a user reported English onboarding. Main still renders native onboarding text as raw English strings; the installed build version has not been independently verified. The selected-language completion flag is now observable, including when the user selects the initial system-default language. An isolated simulator UI fixture exercises the actual production root from language selection through native onboarding in German and English; five AppLanguageTests and the new UI test passed on iPhone 17 Pro, and the simulator build passed. An iPhone installation and main merge remain separate actions.

## PR review follow-up, 2026-11-18

The existing GitHub review identified English routing-shaping preference names and bare research duration units in German. Both now use German presentation copy while preserving the underlying values and English output. RouteLocalizedCopyTests and ResearchRoutePresentationTests passed in the simulator; the first run exposed a missing Swift return and the corrected rerun passed. CodeRabbit was skipped at the user’s request.
