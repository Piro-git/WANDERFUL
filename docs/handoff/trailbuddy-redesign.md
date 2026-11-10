# Handoff: Trail Buddy redesign

Branch: `claude/trailbuddy-redesign`; sole writer. Continue here, no rebase / force-push / deploy / merge to main.

## Completed checkpoints

1. Merged `origin/main` at `b8e3f8f` into the WIP. Kept main’s access gate, parent-owned navigation, understanding and route-shape choices; styled those choices on the Trail Buddy home. Simulator build passed. Clean-main unit baseline: 1,023 pass / 10 fail / 3 skip; merged branch: 1,024 pass / 9 fail / 3 skip, no new failing case.
2. Full results cards with native photo-first pager, final static Apple Maps route, attribution separate from route navigation, and compact distance/time/ascent. All image-failure modes, swipe, localization and largest German text passed. 69 focused units and core composer / tab / loop / point-to-point UI checks passed.
3. Merged main’s `a07abda` / PR #7 **before detail edits**. All 83 dynamic-research / saved-route native tests and 7 backend story tests passed.
4. Restyled detail with the shared photo/map hero, real measured stats and finite elevation samples, optional named-stop photos, request comparisons and Before you go. Weather retains the existing validated `ROUTE_WEATHER_ENABLED` gate. Packing, restrictions/recheck, save, GPX and terrain preview remain available. Start/share stay in the bottom safe area; tab bar hides only on the selected detail stack.

## Narrative / photo decision (coordinator request)

- “Unterwegs” / “Along the way” is reserved for `RouteGuideStoryView`.
- Named images use “Fotos der Stopps” / “Stop photos”; the old waypoint timeline uses “Routenpunkte” / “Route points”. The duplicate older photo gallery is suppressed only in the new detail.
- Reason: a sourced narrative, place images and route points are different kinds of evidence. Distinct headings keep them understandable without duplicate Along the way sections. The narrative uses the same `section.text`, ordering, provider footnote and spoken prefixes as main. Only surface, type and marker contrast changed; backend composition/copy are untouched.

## Detail verification

- 28 preparation/release units and 55 GPX units passed.
- Photo source sheets pass in English and German; the earlier detail source failure is resolved. Story labels and full text at accessibility XXXL pass. The story UI test now explicitly selects its language instead of inheriting a previous test’s preference.
- End-to-end light **and** dark: home → loops → detail → map → packing; toggling a real list item and restoring it passed. Repeated after the final map-attribution layout fix. GPX system handoff passed.
- Initial UI findings (gallery page mismatch, large-type overlays, hit region and inherited accessibility IDs) were corrected and retested. Apple Maps attribution is not covered by the detail panel.
- Actual simulator screenshots and exact baseline failures: `docs/design/trail-buddy/VERIFICATION.md` and `screenshots/` beside it. Routes/photos there are explicit synthetic test fixtures, not live-route evidence.

## Guidance checkpoint — complete

- Turn banner uses existing mapped instructions and verified sign codes, with a neutral icon for unknown codes. It is suppressed for stale/off-route/paused states. Accessibility sizes keep the instruction in the scrollable bottom summary.
- Heading-up orientation follows the mapped segment at the current projection. It is **not** a new device-compass/heading measurement; the GPS position dot remains a position marker. Native compass controls are scoped to this map, bounded to 44 points and placed away from the status bar.
- Decorative Trail Buddy sits on the existing measured-progress bar. Remaining distance, estimated remaining time and progress use existing model data. No invented arrival time, remaining climb, POI facts, guide teaser or Ask your guide chat.
- 41 navigation units passed, including unknown instruction signs, invalid/degenerate bearings and date-line direction. All 7 existing guidance UI flows passed: permissions, reduced accuracy, restrictions, off-route, completion, accessibility and pause/resume/end. Final rechecks after compass placement passed for accessibility, the full control flow and light/dark guidance (including cancelling End).
- Final screenshots: `guidance-light.png` and `guidance-dark.png` in the QA folder. Earlier UI findings/failing runs are recorded in the verification report; final focused checks pass.

## Publication / limitations

All requested implementation steps are complete. Draft PR: [#9](https://github.com/Piro-git/WANDERFUL/pull/9), base `main`, head `claude/trailbuddy-redesign`; registered with the task thread. Main through `0b5614f` is merged: its change after `a07abda` was one handoff document, and the merge did not change the tested app source. Next action is review of the draft, followed by physical-device / live-provider acceptance when explicitly requested.

The last full unit run is the merge-baseline comparison above, not a claim that the entire suite is green. Later scoped checks pass; original baseline failures remain documented. No physical-device, live-provider or spoken VoiceOver validation. No manual deployment, database change or merge to main. GitHub reports the repository-managed Vercel preview check separately; no deploy tool was invoked by this task. Build data/logs stay in the task cache; the existing iPhone 17 Pro was reused, no simulator created, final free space was above 9 GB.

## PR #9 review fixes and personal-device handoff

- Compact result scene/header/request chips, expandable planning notes, shorter normal media and bottom clearance. Light/dark UI tests assert the first measurements clear Plan without scrolling and the last measurements clear it after scrolling. The screenshot capture waits out push animation. Saved | Plan | Profile remains unchanged.
- Maneuver distance uses only a positive distance to the next validated turn/arrival projection; Continue/start/reached-only cases omit distance. The app-language formatter is shared across affected route summaries, guidance, elevation and waypoint numbers (`10.2` en / `10,2` de; `h:mm h` duration). Existing conservative guidance estimate rounding is retained.
- Native MapKit attribution only; smaller tethered start marker without coordinate changes; compact photo credits with complete info-sheet source. No changes to backend story, pack list, photo eligibility, weather gate or routing fallbacks.
- Simulator review: 42 focused units and 10 UI tests passed, with light/dark, both languages, image failures/swipe/source flow, largest text, detail/map/packing and navigation controls. Final nearby-turn boundary + largest-guidance capture recheck is documented in VERIFICATION.md. New PNGs are synthetic offline fixture captures; full-suite baseline caveats remain.
- Device update is explicitly authorized: copy the ignored personal-test configuration only for the final build; retain the existing app identity and saved-data container, never uninstall. Build/cache output stays in the task cache; stop a device build below 4 GiB. Remove dedicated device build products after installation. No live planning by the agent. The exact final installed commit/build and launch outcome are recorded in the PR receipt following this checkpoint. Owner acceptance: Home, existing saved-route detail, optionally an owner-initiated plan. Spoken VoiceOver, live routing and real GPS are not established by these tests.

Final recheck passed: 42 native tests (including the nearby-turn boundary) and the largest dark guidance UI/capture. All affected simulator screenshots have been visually reviewed. Physical update/launch is a separate subsequent operation; see the PR receipt for its actual outcome.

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
