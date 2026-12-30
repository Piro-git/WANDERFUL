# Task handoff

- Task / branch: new mascot artwork and wardrobe / `codex/mascot-refresh`
- Status: ready for review (artwork and prototype, not used in the app yet)
- Last writer: local; handed off
- Goal: a revised, playful and approachable mascot that fits the app's illustration style and that
  people can personalise during onboarding

## Completed and decisions

- Evolved the existing mountain instead of replacing it, so the app icon, website and films stay
  recognisable. The scout neckerchief picks up the owner's choice from the November selection.
- Five poses, a portrait, eight finished looks, and 29 layers for 3888 combinations in
  `docs/design/mascot/`, with build scripts and a README.
- Clickable prototype of the onboarding step (German): finished looks first, then colour, headwear,
  outfit and companion, plus a shuffle button.
- No app, icon, website or backend file changed.

## Checks

- `build.py` and `prototype.py` reproduce the committed files; `xmllint` accepts all SVG files.
- Every pose with every item (121 files) rendered with Apple's SVG engine: no artwork is cut off.
- Seven looks stacked from the layers match the finished files pixel by pixel.
- Prototype: every option clicked in Chrome plus 200 shuffles, no script error, exactly one
  selected option per tab, buttons at least 44 × 40 px.
- Not run: iOS build and UI tests, because no app file changed. The prototype has no dark mode and
  was not tested with VoiceOver or large text; that belongs to the SwiftUI version.

## Remaining and next action

- The owner approves the look or asks for changes.
- Then add the layers to the asset catalog, replace `WanderfulMascot` with a view that reads the
  saved look, add the onboarding step (proposed after the interests page, always skippable) and the
  same editor in Profile. Update UI tests that count or name onboarding pages.
- Idea: take the companion from the "Who usually comes along?" answer, for example the dog.

## Continuation

Fetch this task branch, inspect its commit and read this file before editing.
