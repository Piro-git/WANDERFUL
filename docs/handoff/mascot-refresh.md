# Task handoff

- Task / branch: new mascot artwork / `codex/mascot-refresh`
- Status: ready for review (artwork proposal, not used in the app yet)
- Last writer: local; handed off
- Goal: a revised, playful and approachable mascot that fits the app's illustration style

## Completed and decisions

- Evolved the existing mountain instead of replacing it, so the app icon, website and films stay
  recognisable. The scout neckerchief picks up the owner's choice from the November selection.
- Six SVG files with PNG exports, a build script and a README in `docs/design/mascot/`.
- No app, icon, website or backend file changed.

## Checks

- `python3 build.py svg` reproduces the committed SVG files; `xmllint` accepts all six.
- Rendered with Apple's SVG engine (NSImage) and Chrome; no artwork touches the edge.
- Checked visually on the light and dark home scene and down to 22 px.
- Not run: iOS build and UI tests, because no app file changed.

## Remaining and next action

- The owner approves the look or asks for changes.
- Then replace `wf.mascot`, add the poses to the asset catalog, use them on the matching screens,
  and update the app icon and the website. Check every screen that shows the mascot.

## Continuation

Fetch this task branch, inspect its commit and read this file before editing.
