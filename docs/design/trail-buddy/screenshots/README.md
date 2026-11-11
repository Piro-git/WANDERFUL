# Simulator evidence

Real captures on the existing iPhone 17 Pro / iOS 26.5. Home uses the deterministic test composition. Route cards use explicit offline synthetic route and image fixtures, not live routing or photographs of real places. These are implementation QA, not App Store assets.

- `home-light.png`: home with current main’s route-shape controls.
- `results-photo-light.png`: actual synthetic image, independent attribution action and compact measured stats.
- `results-photo-xxxl.png`: German accessibility XXXL; label above image and credit below it.
- `results-map-light.png`: last pager page, Apple Maps snapshot of the synthetic fixture path.

See `../VERIFICATION.md` for failures, fixes and checks not performed.

Final detail QA adds `light-*.png` and `dark-*.png` for home, results, detail and packing. `detail-photo-light.png` uses the labeled synthetic image fixture; `story-xxxl.png` shows the synthetic backend-story fixture without changing its text. These verify layout and interactions only. Narrative language follows the prompt; interface labels follow the selected app language.

`guidance-light.png` and `guidance-dark.png` show the final heading-up map, mapped-turn banner and decorative mascot on measured progress. Their position/progress data are synthetic GPS fixtures; they do not establish physical-device navigation acceptance. No Ask your guide UI was added.

PR #9 review round replaces all affected captures after the compact header/format/attribution fixes. `light-results-last.png` and `dark-results-last.png` show bottom clearance; `guidance-xxxl-dark.png` records the largest guidance layout. Normal result captures assert all first-card measurements above Plan and horizontal bounds before capture, with a settled push transition.

Loading follow-up: `loading-light.png`, `loading-dark.png`, `loading-xxxl-reduced-motion.png` (German), and `loading-xxxl-stages.png` verify the actual held offline planning state and reachable cancel/stages. `loading-motion.mp4` is a 4.8-second crop of the decorative mascot scene from a real simulator recording. The sketch is an illustration, not route geometry or provider progress.

### Stop-map follow-up (2026-11-11)

`stops-results-snapshot.png`, `stops-detail-map.png`, `stops-loop-light.png`, `stops-point-dark.png`, `stops-largest.png`, `stops-focused-light.png`, `stops-list-light.png` and `stops-list-largest.png` show the simulator-only stop fixture. One stop has a labelled synthetic image, one lacks a usable coordinate (no pin 2), and one has no photo. Names, route geometry and measured values are test data, not verified place facts; the original provenance fingerprint intentionally fails for the changed test geometry. See VERIFICATION.md for the precise test status and photo diagnosis. The map tiles are Apple Maps, not a live route-planning result.
