# Trail Buddy verification

## main baseline — 2026-11-09

`origin/main` at `b8e3f8f`, clean detached checkout. Xcode / iPhone 17 Pro simulator, iOS 26.5. No credentials copied into the checkout.

Unit tests: 1023 passed, 10 failed, 3 skipped (1036 total).

Existing failures:

- `BackendRouteClientTests/testBackendGatewayCancellationStopsTransportAndRejectsLateResponse()`
- `StoreKitCatalogTests/testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions()`
- `OutdoorAdventurePlanningCoordinatorTests/testCoordinatorInvokesClientExactlyOnce()`
- `PlannerViewModelResearchGuidedPlanningTests/testPartialDisplaysVerifiedAlternativesWithBoundedNoticeAndAllContext()`
- `PlannerViewModelResearchGuidedPlanningTests/testReadyInvokesCoordinatorOnceWithoutLegacyRoutingAndForwardsOnlyAdaptedIntent()`
- `OutdoorAdventurePlanningClientTests/testResearchLedCallerConsumesBackendGeneratedSyntheticFixture()`
- `ReleaseSurfaceTruthTests/testRouteSuggestionsExposeOneCompleteOuterAccessibilityAction()`
- `OutdoorAdventurePlanningCoordinatorTests/testUnsupportedPreservesNormalizedIntentRatherThanRequestIntent()`
- `StoreKitTransactionLifecycleTests/testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess()`
- `StoreKitTransactionLifecycleTests/testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration()`

The MCP test call timed out after 300 seconds; its existing Xcode process completed. Counts above come from the finished `.xcresult`, not the timed-out tool response.

Simulator builds and fixture checks do not prove live routing, physical-device acceptance, App Store readiness, StoreKit entitlement setup or VoiceOver audio behavior.

## Merge checkpoint

Simulator build-for-testing succeeded. Branch units: 1024 passed, 9 failed, 3 skipped. All failures are in the baseline set; the baseline-only cancellation timing failure passed on the branch. This establishes no new failing unit-test case, not a fully green suite.

Added a focused UI test for the route-shape selection surviving tab switches; execution follows with the screen checks.

## Results checkpoint

- 69 focused unit tests passed (photo eligibility/resolver/nearby search, map thumbnails, route accessibility and release surfaces). The pre-existing accessibility source assertion now targets the actual card component instead of its former file.
- Core UI: composer, route-shape selection across tabs, three loop options and point-to-point production actions passed.
- Final results UI: all five photo-failure modes, largest German text, photo-to-map swipe and localized route copy/statistics passed. The source-flow test passed for English, then failed opening the source sheet in the **old German detail** (not the result card). This remains a step-3 check; the suite is not reported as fully green.
- Screenshot QA found and corrected a loaded-gallery page mismatch and oversized overlay labels. The media header now uses the native page-style TabView, resets when gallery identities change and has a bounded hit region. Accessibility text moves below media; comparison labels move above it at large sizes.
- Dark appearance and full detail/packing verification follow in step 3. Spoken VoiceOver and live provider calls have not been tested.

Screenshots in `screenshots/` are real simulator captures with explicit offline test fixtures. The cyan/yellow image says SYNTHETIC UI FIXTURE; it is not a place photograph. The route geometry/stats shown there are test data, not proof of a real supported route.

## PR #7 merge baseline

Merged `a07abda` before detail edits. All 83 dynamic-research / saved-route native tests and all 7 backend story tests passed. No narrative or backend behavior changed.

## Detail checkpoint — final results

- Build and 28 preparation/release units passed; all 55 GPX exporter/lifecycle units passed.
- Source-sheet flow passed in both languages. The old-detail source-action failure is resolved. Measured-copy UI and the largest route-comparison layout passed.
- Narrative step labels and full accessibility XXXL text passed. The test language is now explicit so an earlier German run cannot relocalize its English section title.
- End-to-end light and dark flow passed, including map presentation, hidden detail tab bar, packing-list access, changing a packed state and restoring it. The final visual run was repeated after removing the overlap that covered map attribution. GPX system handoff passed.
- The backend narrative strings, order, providers and spoken prefixes are unchanged. “Stop photos” and “Route points” distinguish the adjacent photo/waypoint content from “Along the way”. Weather remains behind the existing validated flag; finite elevation and actual decoded stop images gate optional cards.
- QA snapshots are committed under `screenshots/`: normal light/dark home, results, detail and packing, a synthetic photo detail, and the largest story layout. VoiceOver structure/labels were checked through runtime accessibility trees and UI tests; spoken VoiceOver and physical-device guidance were not tested.

## Guidance checkpoint — final results

- 41 focused native tests passed: guidance geometry/model/temporal/location stream behavior, plus presentation tests for unknown signs and bearings including the date line. Routing and location-service behavior remain unchanged.
- All 7 existing guidance UI flows passed. A new light/dark visual test passed, including keeping guidance after End confirmation. After relocating/bounding the scoped native compass, the large-type dark/increased-contrast/reduced-motion test, pause/resume/end flow and light/dark visual test passed again.
- Screenshot review caught the compass near the status area and corrected its placement. A direct one-shot cancellation tap was transiently missed in a dark visual run; the final test uses the suite’s existing bounded tap-until-navigation helper and passed. No unresolved final focused UI failure remains.
- Turn banner is shown only with fresh on-route guidance; existing off-route/stale/permission/completion states remain. Progress and remaining estimates come from the existing model. The map follows the route-segment bearing, not an invented device heading. No arrival time, remaining ascent, POI facts or guide-chat UI is fabricated.
- `guidance-light.png` / `guidance-dark.png` are final simulator captures of explicit synthetic route/GPS fixtures. VoiceOver labels, grouping, controls and text-size layout were checked through UI tests/runtime trees; spoken VoiceOver, real GPS, live routing and physical-device behavior remain untested.

The full suite is **not** claimed green: the earlier full baseline/branch counts remain the comparison record. Later focused suites above passed. No manual deployment or database operation was performed by this task. GitHub also reports the existing repository-managed Vercel preview check; no deploy tool was invoked.

## Review handoff

[Draft PR #9](https://github.com/Piro-git/WANDERFUL/pull/9) targets main from `claude/trailbuddy-redesign`. Main through `0b5614f` is merged; the final main update contains only an existing handoff note and changes no tested app/test source. Source and QA checkpoints were pushed normally, with no rebase or force-push. Review and physical/live acceptance remain separate from these fixture checks.

## PR #9 coordinator review round

- Results use a 72-point scene, compact place/count header, two-line request and typed request chips. Full planning notes remain expandable. The default media is 220 points; accessibility media remains 250 points. Bottom content padding clears the raised Plan control. UI geometry assertions verify all three first-card measurements above the Plan button without scrolling, and all last-card measurements above it at the end, in both appearances. Screenshots wait for the navigation animation to settle and assert horizontal bounds.
- Navigation skips Continue/start and reached instructions when looking for the next actual maneuver. Distance comes from the existing validated instruction projection minus accepted route progress; no positive projected maneuver means no distance line. Tests cover a future turn, a nearby turn and Continue/reached-only cases. No routing, location acceptance or progress logic changed.
- Route measurements use the selected app language explicitly: `10.2 km` in English, `10,2 km` in German, and `4:06 h` for duration. Guidance retains its existing upward estimate rounding; it uses the same clock notation. Result/detail summaries, recent routes, elevation/waypoint measurements and map accessibility values share this presentation.
- Removed the extra copyright pill; MapKit's own Maps attribution remains visible. The start marker is smaller and visually offset with a tether to the unchanged geographic point, leaving Ilsenburg readable in the fixture capture. Photo captions show place (or honest nearby-photo label), author and license; the full source/action remains in the info sheet.
- Targeted simulator checks: 42 native tests and 10 UI tests passed. This includes photo failure modes, photo-to-map swipe, English/German values and sources, largest German text, the complete largest story, result comparison at accessibility XXXL, guidance at largest text/dark/increased contrast/reduced motion, and home → results → detail → map → packing in light/dark. The final boundary/native and largest-guidance capture recheck is recorded below. An initial compile error and an old duration-format assertion were corrected; neither is an unresolved failure.
- All affected QA PNGs are recaptured from offline synthetic fixtures, including additional last-card and largest-guidance evidence. No live planning was triggered. The earlier full-suite baseline remains the comparison; this round does not claim a green full suite, spoken VoiceOver or real GPS acceptance.

The authorized personal iPhone update follows the final source/docs checkpoint, using the ignored personal-test lane and the existing bundle identity without uninstalling. Installation/launch outcome and exact installed commit are recorded in the PR receipt after the operation, so the installed source remains the final branch commit.

Final recheck: all 42 native tests passed again, including a maneuver within 20 meters; largest dark guidance passed again and its new screenshot was captured. Visual review confirms default first-card metrics and the last card clear Plan in light/dark, one native map attribution, readable Ilsenburg and no zero-distance banner.

The new largest-guidance capture exposed a title/status wrapping defect despite the original existence assertions passing. Accessibility sizes now stack those labels vertically; the UI test additionally scrolls to and verifies the Pause control is hittable. Both final guidance tests (largest dark and normal light/dark) passed after this fix. The header and scrolled controls are captured separately (`guidance-xxxl-dark.png`, `guidance-controls-xxxl-dark.png`).

### Initial physical-installation attempt — account blocker (resolved below)

The personal-test configuration was copied only into its ignored local lane. The device compile succeeded with signing disabled, which proves compilation only and is **not** an installable/installed signed build. Signed attempts, including a retry after waiting, failed with Xcode “No Accounts” and a missing matching iOS development provisioning profile. No app was installed, uninstalled or launched by this round; the existing saved-data container was not touched. Dedicated device build data and the temporary configuration copy were removed; the original private configuration remains untouched.

Required action at that checkpoint: sign in to the existing Apple ID/Personal Team in Xcode → Settings → Accounts, then retry the final branch commit's signed personal build/install. At installation time keep the paired phone unlocked and connected. After success, ask the owner to check Home and an existing saved-route detail, and optionally initiate a plan themselves. No live planning by the agent. Exact source checkpoint and installation status are in the PR receipt; the review remains Draft.

### Personal iPhone recovery — 2026-11-10

After the owner signed into Xcode, the signed personal-test device build and strict signature verification passed. Installed Wanderful Local 1.0 (build 1), bundle `com.piroscheibe.wanderful.local`, as an update without uninstalling. The signing profile includes the requested phone and matches the app identifier/team/entitlements. iOS initially blocked launch until the owner released developer trust; the owner then confirmed the app opens. A normal agent launch succeeded and the app process was present in the follow-up device query. No UI-testing arguments or live planning were used.

This documentation checkpoint is followed by the final signed build/update and cleanup; its exact installed commit and cleanup receipt are recorded in PR #9. The original private configuration is unchanged and never published. Simulator test results remain those above; no app source changed for the installation recovery. Owner confirmation currently establishes that the app opens, not acceptance of Home, saved-route detail or live planning. Ask the owner to inspect Home and an existing saved route, and optionally start their own plan. Real GPS and spoken VoiceOver remain untested. Draft review remains open; no merge or deployment.

## Route-generation loading follow-up — 2026-11-10

- Replaced the old progress ring with the existing Trail Buddy asset and a decorative planning-paper scene, using the established mint/forest palette, rounded cards and speech card. Native SwiftUI phases provide a short look/lean/crouch/hop/settle cycle. It is decorative, not a route, a percentage or a claim about backend progress.
- Reduce Motion and an inactive app scene remove the phase animator entirely. The illustration is hidden from accessibility; actual stage titles/status values remain readable. Prompt and intent-understanding content are retained, with understanding available in an expandable card.
- Cancel remains fixed at the top, outside scrolling and clear of the raised Plan control. The loading view has an explicit accessibility container, preserving its child action identifiers. Stage icons reserve their scaled width so they do not overlap text at the largest sizes.
- 39 PlannerViewModel unit tests passed, including cancellation/late-response handling. Normal loop results passed. The final loading UI test passed for English light, English dark, and German accessibility XXXL with increased contrast/Reduce Motion: loading content, reachable last stage, minimum cancel target and actual cancellation back to recovery.
- Early QA exposed a two-second fixture timeout, a lower cancel overlap, inherited accessibility identifiers and icon/text overlap at XXXL. Those are corrected; the final focused checks pass. Only the debug simulator fixture can hold generation for QA, with a longer fixture-only timeout. Production timeouts, providers and routing logic are unchanged.
- New `loading-*.png` captures and a short `loading-motion.mp4` crop show the actual offline simulator fixture. The video crop contains the decorative scene; it is not a performance profile or a live planning result. Existing full-suite baseline limitations remain. Spoken VoiceOver, live planning, real GPS and physical-device animation acceptance are not established by these checks.
- The signed personal-phone update follows this checkpoint; the exact installed commit/build, launch and cache-cleanup outcome are recorded in PR #9. No live planning is initiated by the agent. The PR remains Draft.

Final loading recheck after the icon-width and German stage-label polish passed in all three variants. The underlying typed stage/status data are unchanged; German labels are a view-only presentation of those stages.

## Researched stop maps/photos — 2026-11-11

Scope: sourced stop pins, list selection, combined loop endpoint, exact stop-photo eligibility, nearby-photo separation. No live planning or backend changes.

- Native checks: **61 tests passed** in RouteCardStopPhotoTests, RouteStopGeometryTests, RouteThumbnailServiceTests, WikimediaCommonsPhotoResolverTests and WikimediaCommonsNearbyPhotoSearchTests (`stops-selection-tests`). These include sparse/date-line geometry, rejected media/identity/licence/author data, no name-based substitution, named photo decode/cache, an exact listed photo beyond the old proximity gate, unusable-coordinate numbering gaps and snapshot cache invalidation. Photo units were rerun after the final presentation polish.
- Source-sheet/navigation tests passed in English and German; all five no-photo/invalid/offline/corrupt/pending-image navigation cases passed (`stops-final-tests`). Subsequent changes concern map presentation only.
- Final UI acceptance: **both focused tests passed** (`stops-polished-tests`): result snapshot → detail pager map, and list → selected map → marker tap, repeated for loop/light/en, point-to-point/dark/de and accessibility XXXL/de with Reduce Motion. Caption height is explicitly asserted for the largest map sheet; pin 2 is absent and numbering stays 1/3. All eight new captures were reviewed, including full attribution, page-control clearance and long names. The final 11 photo/presentation units passed again.
- Earlier failures are not hidden: a fixture initializer initially failed compilation; two obsolete/interrupted attempts were abandoned before acceptance. A missing sheet selection and then MapKit's remapped/clipped annotation caption caused assertion failures. An anchored caption was visibly clipped at the left edge, so the selected name moved to an external card. A subsequent simulator run lost the app during scrolling with no available crash report; a repeated run passed. Screenshot review then exposed pager overlap and ineffective sheet font inheritance; the final recheck explicitly asserts the largest caption height.

New `stops-*.png` files are **synthetic offline fixture** captures on the reused iPhone 17 Pro. The test image is a labelled pattern, not a place photo. No live stops/photos for Yosemite or Stubaital were fetched. The deliberately changed route path has a mismatched original provenance fingerprint; its verification warning and disabled production actions are expected in these QA captures. A coordinate-less record is not accepted by the production DTO: the simulator-only negative fixture uses an invalid coordinate, is never persisted, and gets no invented pin.

Photo diagnosis: the extra frontend 100 m gate was redundant with new backend stop validation and mixed geometry with photo identity; it was removed for listed, validated, non-excluded stop images. This is a demonstrated exclusion condition in fixtures, not proof of why the owner's bridge image was absent. Exact identity references and eligible, downloadable Commons media still have to exist. Full attribution remains in the info sheet; nearby gallery entries have no stop name and the strip does not request them.

The whole suite was not rerun; the historical main/branch baseline caveats above remain. VoiceOver labels were checked through XCTest's accessibility hierarchy, not spoken VoiceOver. No real-GPS, live-provider or physical-device visual acceptance is established by these fixtures. The personal-phone install/launch receipt follows the final checkpoint in the Draft PR.

Final largest-map visual recheck (`stops-final-map-tests`) passed after the propagated font revealed an oversized terrain-preview label. At accessibility sizes that existing action now uses a labelled 56-point icon button; the test verifies its width and that stop 3 remains hittable. The external caption retains the largest font and full name. Map pins use compact 44-point glyphs with high-contrast borders; their full spoken labels and the scalable selected caption carry the text. Final updated captures were reviewed.

## Round 2 — remaining screens and archive stop photos (2026-11-11)

Base: freshly fetched `origin/main` / PR #9 merge `0cf33fc`. Branch: `codex/trailbuddy-redesign-2`; [Draft PR #12](https://github.com/Piro-git/WANDERFUL/pull/12). Reused the existing iPhone 17 Pro simulator, iOS 26.5, with parallel simulator testing disabled. No live planning, backend edits, database operations or manual deployments.

The shared mint/ink palette, rounded type, mascot, own icons and `wanderfulCard` now cover Saved (empty/populated), Profile/about/privacy/help, account, Trail Profile editor, language selection, all eight onboarding steps plus loading/recovery, preparation, the existing debug editor, weather, stays, local conditions, offline preparation, wish matching, research cards/web/source views, the 3D entry and the disabled paywall. Native form controls and the existing flow/state remain. Safety/provider wording is unchanged; unresolved wishes retain dashed sand treatment.

### Native checks

The final focused native run passed **160 tests**, including 22 Commons resolver tests, photo eligibility/decoding, contrast, thumbnail/cache identity, preparation, onboarding/profile models, account, Premium gates, weather/stays, research presentation and release surfaces. No full-suite green claim: the historical baseline failures above remain the full-suite comparison record.

Resolver fixtures cover TIFF/PDF/SVG originals with PNG thumbnails and Public domain/PD short names without a licence URL. The fallback is the exact Commons file page, with the author retained. Non-raster or missing thumbnail MIME, unknown licences (including an unknown PD prefix), missing author and an unrelated licence URL are rejected. Existing exact P18/OSM identity, coordinate/distance and trusted-host tests remain. Fixtures model the reported archive metadata shape; they do not establish a live download for Q97028828 or a new Yosemite route.

### Visual and accessibility checks

The main matrix passed in light, dark and accessibility5 (largest text) with Reduce Motion; the largest matrix also enables Increase Contrast. Additional captures cover loaded synthetic weather, expanded accommodation/research and the complete photo-source surface. `ROUND2_SCREENSHOTS.json` now inventories the representative compressed review copies in `screenshots/`, with dimensions, byte sizes, current SHA-256 and original PNG SHA-256 (see the review-footprint note below). All route/forecast/place/research data in these captures are explicit synthetic fixtures, not live outdoor evidence. MapKit's basemap/attribution is retained.

The screenshot review found issues that existence tests alone missed: oversized manual icons overlapped research text, the copilot/profile headers made titles too narrow, native preference values truncated at the largest size, and long onboarding actions consumed too much vertical space. Decorative icons are now bounded; headers, must-have labels and preference values stack at accessibility sizes. Compact visible onboarding actions retain their complete spoken labels and original actions; repeated eyebrow copy is omitted at accessibility sizes. The final largest-text recapture and interaction rechecks passed after these corrections.

Own interactive weather/source/packing/editor targets use at least 44 points; native form controls remain native. Dynamic Type and labelled selection/packed states are preserved. Token tests check text against mint, field, surface and sand in both appearances and increased contrast. White numbered-stop text has contrast **8.09:1 light / 6.14:1 dark**, and **11.49:1** in increased contrast. Stop pins use berry rather than the green start; endpoint size and numbers also distinguish their roles. Snapshot cache identity includes increased contrast, and Reduce Motion suppresses its fade.

Spoken VoiceOver, real GPS and physical-device visual acceptance are not established by these tests. Accessibility labels/actions are checked through code and XCTest's accessibility hierarchy. The static result map remains hidden from VoiceOver to avoid duplicating the route action; its rendered marker colour is checked in screenshots instead of exposing a QA-only spoken element.

### Earlier candidate failures and final receipt

An initial weather snapshot host lacked the newly required theme and crashed; its corrected native rerun passed. Pre-acceptance compile errors were corrected. A single map-toolbar tap was transiently missed; the bounded retry passed in the main matrix. The first new marker test incorrectly queried the intentionally hidden static map through accessibility; it was replaced by a rendered-colour check. Two existing critical-path tests still expected a tab bar in detail, contrary to round 1's accepted design; they now return to results before selecting Profile/Saved. Their passing final outcomes and the final largest-text check are recorded below.

Build/test output remains in the dedicated round-2 cache until export and installation. Space is checked before every build. A below-4-GiB pause was resolved by removing generated round-1 build/test packages; source, published screenshots, summaries and handoff receipts were retained. The dedicated round-2 cache and copied ignored configuration are removed after the final personal-phone update. Exact installed commit and actual install/launch/cleanup outcome are recorded in PR #12 after that operation; no app is uninstalled and no agent live planning is initiated.

Final acceptance: the **160 native tests and all six final UI rechecks passed** (`polished`), including the rendered numbered snapshots in all three variants, the corrected largest layouts, normal/largest onboarding, disabled-Premium flow and save → back → Saved → reopen → remove. The earlier accepted main matrix, supplementary details, both-language photo-source separation, stays/source access, explicit-none/unknown onboarding, loop and point-to-point fixture flows provide the remaining scoped coverage. After the final snippet reading-surface change, seven DynamicWebResearch units and the original-research preservation / three-variant UI checks were rerun. The provider's original blocks, citations, suggestions and CSP restrictions remain; default document text now scales with Dynamic Type on an explicit light backdrop in both appearances.

The original acceptance inventory contained **165 PNGs (55 per variant)**; the review selection below replaces those files in the PR’s final tree. All captures were visually reviewed, including the replaced largest-type images and final marker snapshots; no unresolved focused layout failure remains. Historical full-suite and physical/live/spoken-VoiceOver limitations above still apply. PR #12 records the subsequent actual phone installation and cache-cleanup receipt.

### PR #12 review — screenshot footprint

The final tree retains **61 JPEGs / 9,132,159 bytes (9.13 MB decimal)** instead of the original 165 PNGs. All revised screens/states retain a light capture (44 including four useful scroll continuations). Five dark captures demonstrate distinct empty-state, packing, source-sheet, research reading-surface and map contrast. Twelve accessibility5 captures retain the layouts that required special reflow and the numbered-map contrast check. The deleted repeats add no separate coverage to this review selection; the earlier test results above are unchanged.

These are JPEG quality-80 review copies, resized proportionally to at most 1800 px on the longer edge (828 × 1800 for the portrait captures), not pixel-identical raw screenshots. No UI/content was composited or edited. Representative text, photo-source, map and largest-type copies were visually checked for readability after conversion. The manifest records both the new file hashes and the source PNG hashes. All 165 round-2 PNGs are removed in a normal follow-up commit; no history was rewritten. The owner’s intended squash merge will omit those deleted large blobs from main.

### PR #12 review — archive ordering and Horsetail identity

Final review check (`review-final`): **103 native tests passed** — 16 card-photo tests, 23 resolver tests, 14 nearby-photo tests and 50 saved-route tests — plus the final pager/swipe UI recheck. The preceding accepted UI run passed all three selected methods: source action/navigation separation in English and German, swipe to the map without opening detail, and largest German text/source reachability. No new live planning or broad full-suite claim.

The new integration fixtures resolve original MIME metadata, decode actual synthetic raster bytes and assert stable ordinary-before-archive ordering, a later ordinary cover even with a full archive budget, preservation of an archive at the end of a full gallery, fallback to archives when ordinary images fail, nearby ordinary images without a named-stop claim, and unchanged stop-strip order. Original MIME provenance survives the resolver/service caches in the photo model. Previously stored metadata with no original MIME stays explicitly unspecified; no pixel/filename heuristic is used. The final pager UI recheck follows the last page-budget correction.

The first candidate run was interrupted after the new test URLProtocol callback crashed on an inherited Main-Actor assertion. Its fixture callback was corrected to `@Sendable`; 102 native tests and the three UI methods then passed. A final inspection added the archive-at-page-limit case; the resulting 103 native tests and final pager UI recheck above all passed. This was a test-harness failure, not an observed production crash.

For Horsetail, the existing saved stop points exactly to `osm:node:6297791485` and has no Wikidata/Commons/photo reference. The authorized exact [OSM node query](https://api.openstreetmap.org/api/0.6/node/6297791485.json) returned only `name=Horsetail Fall viewing position` and `tourism=viewpoint` (version 2). There is no structured depicted-object link, so no waterfall photo is substituted and no new resolver fallback is added. A public-only dated fixture verifies zero requests without a media identity; a synthetic explicit Commons mapping is the positive control. The owner's route export remains private and is removed with the temporary task cache. Full diagnosis and owner decision: `docs/handoff/trailbuddy-redesign-2.md`. The owner separately confirmed the El Capitan Bridge photo and author on the physical iPhone at review.

The new final-head signed Personal-Test update and CI receipt follow this checkpoint in PR #12. The separate temporary empty Personal-Team entitlements file is used; private configuration and task build/diagnosis data are removed afterward.
