# Trail Buddy, second generation (proposal)

A reworked mascot for Wanderful with a wardrobe, 2026-12-30. It is a proposal: the app, the app
icon and the website still use the current `wf.mascot` artwork until the owner approves the change.

| Folder or file | Content |
|---|---|
| `svg/`, `png/` | The mascot in five poses (wave, map, walk, jump, oops) and a portrait |
| `looks/`, `png/looks/` | Eight finished looks: scout, summit, trail-run, bike, winter, rain, bloom, explorer |
| `parts/` | The waving pose as stackable layers: `1-color`, `2-outfit`, `3-headwear`, `4-companion` |
| `onboarding-prototype.html` | Clickable draft of the onboarding step; open it in a browser |
| `figure.py`, `wardrobe.py`, `build.py` | The drawing itself, the wardrobe, and the poses with the export |
| `prototype.py`, `prototype.template.html` | Source of the prototype |
| `render.swift` | Renders SVG files with Apple's SVG engine and reports artwork that touches the edge |

## What stays and what is new

- Stays: the green mountain with the snow cap, the ink outline, the hiking stick and the palette
  of the home scene.
- New: a soft, leaning summit, snow that follows the outline, larger eyes, an open smile, real arms
  with mittens, laced boots with socks, a scout neckerchief without any association's emblem, and a
  small yellow bird that repeats the sun next to the mountain in the logo.

## Wardrobe

- 8 colours, 8 kinds of headwear, 8 outfits and 5 companions. "None" is possible for the last
  three, which makes 8 × 9 × 9 × 6 = 3888 combinations.
- Headwear and outfits are drawn once on the upright body and turn with it, so they fit every pose.
- Stack the layers in folder order. All files share one 200 × 210 canvas, the size of the current
  asset, so no offsets are needed.
- Other poses need their own colour layer: `build.buddy(pose, (color, headwear, outfit, companion))`
  returns any combination as a finished SVG.

## Onboarding step

- The step was dropped from onboarding v2 because one mascot cannot be a choice. This set fixes that.
- Apple's onboarding guidance asks for reasonable defaults and optional customisation. The step
  therefore opens with a finished look selected, and Continue is enough.
- A solid ink frame with the sun check marks the selection. The dashed frame stays reserved for
  requested, unverified route preferences.
- Every option has a text label, so colour is never the only difference.

## Technical notes

- Plain paths only: no clip paths, filters or CSS.
- `python3 build.py` and `python3 prototype.py` rebuild everything except the PNG files.
- Decorative only: the mascot never carries a fact about a route.
