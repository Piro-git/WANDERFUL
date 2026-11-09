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

## Next (in order)

2. Results: full cards, swipe verified Commons photos then Apple Maps route, measured label and distance/time/ascent. Preserve validation, attribution and map fallback.
3. Detail: photo/map hero, real-data sections, weather behind the existing validated flag, preserve packing and production actions.
4. Only after 1–3 are clean: guidance turn banner and mascot progress bar. Do not build Ask your guide: no sourced-facts chat backend.

Run UI checks including Dynamic Type, dark mode, source sheets and routing fallbacks; capture simulator screenshots. Update this file and checkpoint each step, then open a draft PR against main. Do not merge the PR or deploy.
