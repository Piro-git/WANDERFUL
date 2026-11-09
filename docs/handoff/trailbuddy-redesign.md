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

## Next

Step 4 is now eligible: style guidance turn banner and bottom progress bar with the decorative mascot, retaining permission, pause/resume/end, stale/off-route and completion states. Use existing measured progress and estimates only. Do **not** build Ask your guide or its teaser: no sourced-facts chat backend exists.

After guidance checks, review, update this handoff, commit/push and verify remote; open a draft PR against main. No physical-device, live-provider or spoken VoiceOver validation has been performed. Build data/logs stay in the task user cache, and the existing iPhone 17 Pro is reused. Stop new large builds below 5 GB free.
