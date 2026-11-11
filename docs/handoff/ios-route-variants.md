# iOS measured research-route alternatives

- Task / branch: `codex/ios-route-variants`, based on freshly fetched `main` at `9757f8c9e74dbd9e4c08dd5b91eff285e71152be` (backend #11 and iOS #12 included).
- Status: ready for parent review in a draft PR; no merge. Parent owns review/merge.
- Last writer: local implementation agent; handed off after publication; one writer.
- Goal: show the primary and up to two measured research alternatives from the existing single planning response, through results, detail and saved routes.

## Completed and decisions

- `ResearchRouteVariant` decodes the accepted, GraphHopper, geometry-checked/unreviewed envelope into typed kind/label metadata. Unknown kind/label strings are ignored. Each optional entry is decoded independently; malformed entries and containers cannot invalidate the primary. At most two entries are considered; duplicate valid variant IDs are omitted.
- The dynamic client applies the same geometry, distance/duration/elevation constraints, ordered stop/access/photo evidence, conditions and wish-coverage validators to each route. It retains each route's own measured path/stats and stop metadata. No additional plan, AI or provider request obtains alternatives.
- Manual testing found that the existing GraphHopper converter did not bind geometry to requested endpoints. The shared research validator now checks both endpoints against the backend research router's 100 m approach limit, for primary and alternatives alike.
- Alternatives never inherit the primary quality outcome, guide, web research or stays. An explicit variant marker persists the distinction, with German/English disclosure: “Geometrie geprüft, nicht eigens bewertet.” / “Geometry checked, not separately quality reviewed.” No comparison badge appears on variants. Only backend-supplied allowlisted measured labels appear as plain text; kind does not create labels.
- Existing Trail Buddy cards, route-specific map/photo services, statistics, detail navigation and save flow are reused. Primary measured labels are additive. The primary's localized planning notice remains available when alternatives exist.
- New saved fields are optional within the existing schema, so old records need no migration. Route-copy helpers preserve the marker/labels. Reopening a variant preserves its ID, path, stats and evidence; quality outcome/guide restoration is suppressed for variants. Map cache keys retain independent route IDs and geometry. Photos remain bound to their own source/stop identity.
- Manual source/diff review only; CodeRabbit was not used. No backend changes, secrets inspection, production/database actions, live planning, phone installation or manual deployment.

## Checks

- Simulator build succeeded, scheme `TrailMind`, iPhone 17 Pro / iOS 26.5, signing disabled. One existing simulator, parallel testing disabled; no simulator clones. Disk monitored and only this task's obsolete generated test products/captures removed.
- Existing broad-run regressions also passed: 45 GraphHopper client, 20 parser, 39 planner-model and seven theme/accessibility tests.
- Nine new native tests cover absent/empty/malformed alternatives; independent malformed entries; invalid geometry/endpoints and distance/duration/elevation context; unknown labels/kinds; loop and point-to-point; independent stats/stops/photos/conditions/wish coverage; primary review/guide isolation; cache identity; real file-store save and reopen with localized metadata.
- Final focused run: **106 passed, zero failures/skips**: 33 dynamic-client, nine variant, two comparison-accessibility, nine thumbnail/cache, 50 saved-store and three UI tests. Current-source test build succeeded. The stricter final largest-text capture recheck also passed (one additional UI test), asserting that the entire disclosure stays between navigation and the fixed actions.
- Full task-branch native run: **1,053 passed, 10 failed, 3 skipped**. All nine new tests passed. This is not a green broad suite.
- Eight failures match the documented historical baseline in `docs/design/trail-buddy/VERIFICATION.md`: `OutdoorAdventurePlanningClientTests/testResearchLedCallerConsumesBackendGeneratedSyntheticFixture`; both coordinator cases `testCoordinatorInvokesClientExactlyOnce` and `testUnsupportedPreservesNormalizedIntentRatherThanRequestIntent`; both planner cases `testPartialDisplaysVerifiedAlternativesWithBoundedNoticeAndAllContext` and `testReadyInvokesCoordinatorOnceWithoutLegacyRoutingAndForwardsOnlyAdaptedIntent`; StoreKit catalog exposure; StoreKit revocation and purchase/expiration lifecycle cases.
- The other two failures were reproduced individually on an untouched temporary worktree at **9757f8c**, same simulator and signing setting: `AppAttestServiceTests/testKeychainPersistsOnlyTheInstallationKeyIdentifier` (`keychain(-34018)`), and `RoutePlanningEvidenceTests/testNativeConditionCardsRenderAtStandardAndAccessibilitySizes` (fatal missing `TrailTheme` environment). The temporary baseline worktree was removed cleanly. No new failing native case was identified; a fresh full baseline suite was not run.
- Earlier candidates: fractional fixture milliseconds were rejected by the native integer duration decoder; an invalid 90-minute conditions window was rejected by the one-hour evidence limit. Both fixtures were corrected. A UI query initially selected the wrong accessibility element type and was corrected. Largest-text capture framing was tightened after visual review so the disclosure itself is visible, not merely present in the accessibility tree. These are not hidden as successful runs.
- UI: offline synthetic response through the actual results and detail views in English/light, German/dark and largest German Dynamic Type. Selected variant measurements and review disclosure are asserted. Four representative, visually inspected JPEGs in `docs/design/route-variants/` cover English/light cards, German/dark detail, and the largest German card/detail. Total evidence is approximately 0.5 MB.
- Limits: no live-provider evaluation, physical-device test, spoken VoiceOver, full UI regression suite, App Store/signing acceptance or database/deployment check. Save/reopen is tested against the real native file store, not a full saved-tab UI automation journey. Baseline failures remain outside this task's scope.

## Design review

The change uses existing semantic ink/surface colors, scalable system text, wrapping, and native card/navigation targets. Existing theme contrast tests pass in the broad run. The four captures were checked against the Apple design skill’s accessibility, layout, typography, color and dark-mode guidance: the new comparison/disclosure content adds no fixed-height text region and uses words independently of color. No new critical/high layout finding remains; at the largest size the existing fixed action area consumes substantial space, so reading the detail requires scrolling. This is not a spoken VoiceOver or every-device audit.

## Remaining and next action

Parent should review the draft PR and the endpoint-binding addition, then decide whether to merge. No implementation objection remains beyond the documented baseline/check limits. Main has not been merged or deployed by this agent.

## Continuation

Fetch this task branch, inspect its remote commit and preserve existing work before editing. Read this handoff and `docs/handoff/route-variants.md`; `main` does not contain the iOS alternatives work until the parent merges it. The published head and draft PR URL are in the final receipt.
