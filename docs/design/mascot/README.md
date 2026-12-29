# Trail Buddy, second generation (proposal)

A reworked mascot for Wanderful, 2026-12-30. It is a proposal: the app, the app icon and the
website still use the current `wf.mascot` artwork until the owner approves the change.

| Pose | File | Meant for |
|---|---|---|
| Waving | `svg/buddy-wave.svg` | Home, onboarding, greetings; replacement for `wf.mascot` |
| Showing the map | `svg/buddy-map.svg` | Planning and loading |
| Walking | `svg/buddy-walk.svg` | Navigation |
| Cheering | `svg/buddy-jump.svg` | Finished, saved |
| Oops | `svg/buddy-oops.svg` | Errors and empty states |
| Portrait | `svg/buddy-head.svg` | Avatars and sizes below about 44 pt |

`png/` holds transparent 1000 × 1050 exports of the same files.

## What stays and what is new

- Stays: the green mountain with the snow cap, the ink outline, the hiking stick and the palette
  of the home scene.
- New: a soft, leaning summit, snow that follows the outline, larger eyes, an open smile, real arms
  with mittens, laced boots with socks, a scout neckerchief without any association's emblem, and a
  small yellow bird that repeats the sun next to the mountain in the logo.

## Technical notes

- Every file has the 200 × 210 size of the current asset, so frames in the app keep working.
- Plain paths only: no clip paths, filters or CSS. The arms are filled, so they stay visible on
  dark backgrounds, where the current ink-only arms disappear.
- `python3 build.py svg` rebuilds the SVG files. `swift render.swift png 1000 svg/*.svg` renders them
  with Apple's SVG engine and reports artwork that touches the edge.
- Decorative only: the mascot never carries a fact about a route.
