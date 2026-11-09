# Handoff: Trail Buddy redesign

Branch: `claude/trailbuddy-redesign`. Sole writer in this task. Continue here; do not rebase or force-push.

## Checkpoint 1 — 2026-11-09

- Merged `origin/main` (`b8e3f8f`) with a normal merge. The previous WIP started at `e72cd59`.
- Kept main’s route-access gate, parent-owned route navigation, intent understanding and loop / point-to-point / multi-day choice. Applied the existing Trail Buddy home style to the route-shape selector, including accessibility-size stacking and Reduce Motion.
- Removed the obsolete home hero from the conflict; main’s behavior remains in the new home card.
- Simulator build-for-testing succeeded on the existing iPhone 17 Pro / iOS 26.5.
- Clean main units: 1,023 pass / 10 fail / 3 skip. Merged branch: 1,024 pass / 9 fail / 3 skip. Every branch failure exists on main. See `docs/design/trail-buddy/VERIFICATION.md` for case names and limitations.
- Added a UI regression test for shape selection surviving tabs; not executed yet. No live-provider, physical-device or spoken VoiceOver validation.
- Build data, reports and logs are kept in the task’s `trailbuddy-build` user cache. No secrets copied to the baseline checkout.

## Existing design work

Own vector icons/mascot/scene, adaptive theme tokens, curved Saved | Plan | Profile tab bar and home. Design references: `docs/design/trail-buddy/README.md`.

## Checkpoint 2 — results

- Full route cards: native swipe pager with verified Commons photos first and a static Apple Maps snapshot last; no-photo and image failure paths remain navigable. Attribution/source actions are outside the route-opening button.
- Quiet title/subtitle and distance, compact estimated time, ascent. Validation, photo caches and route-access gate are retained. Requested chips use the dashed sand treatment with an explicit unverified label.
- 69 focused units passed. Core composer / tab state / loop / point-to-point UI tests passed. Results photo fallback, swipe, localization and largest German text passed.
- One unresolved UI failure is in the old German **detail** source-sheet action; resolve in step 3. Dark-mode verification is also pending. Details and screenshots: `docs/design/trail-buddy/VERIFICATION.md`.
- Coordinator update: before detail edits, merge current main including `a07abda` / PR #7. Preserve backend narrative text. Reserve “Unterwegs” / “Along the way” for the narrative; name photos “Fotos der Stopps” / “Stop photos”, and rename the legacy waypoint heading “Routenpunkte” / “Route points”. This separates narrative, images and ordered route points without duplicate headings or inventing facts.

## Main follow-up merge

- Merged main including `a07abda` / PR #7 before changing detail. No conflicts.
- 83 focused native tests (dynamic research payloads and saved-route persistence) and all 7 backend story tests passed. Backend story composition and wording are unchanged by this task.

## Next (in order)

2. Results: full cards, swipe verified Commons photos then Apple Maps route, measured label and distance/time/ascent. Preserve validation, attribution and map fallback.
3. Detail: photo/map hero, real-data sections, weather behind the existing validated flag, preserve packing and production actions.
4. Only after 1–3 are clean: guidance turn banner and mascot progress bar. Do not build Ask your guide: no sourced-facts chat backend.

Run UI checks including Dynamic Type, dark mode, source sheets and routing fallbacks; capture simulator screenshots. Update this file and checkpoint each step, then open a draft PR against main. Do not merge the PR or deploy.
