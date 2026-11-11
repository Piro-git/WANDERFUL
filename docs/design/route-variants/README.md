# Measured research alternatives — simulator evidence

Captured 2026-11-11 from the current task source on iPhone 17 Pro / iOS 26.5.
The response is the synthetic offline fixture `TrailMindTests/Fixtures/dynamic-research-variants-offline.json`, not a live route evaluation. Existing Apple map/routing attribution is retained.

- [English light results card](variants-card-en-light.jpg): primary plus independent 5.5 km / 40 m alternative, labels and review disclosure.
- [German dark route detail](variants-detail-de-dark.jpg): the selected alternative's map, stops, statistics and disclosure.
- [Largest German results card](variants-card-de-xxxl.jpg): vertically reflowed measurements and complete disclosure.
- [Largest German detail](variants-detail-de-xxxl.jpg): complete disclosure visible between navigation and fixed actions after scrolling.

Four JPEGs, proportionally resized to 1500 px maximum, quality 80; approximately 0.5 MB total. All four were visually inspected. Final focused run: 106 tests passed (103 native, three UI); the stricter final largest-text framing recheck also passed. These checks do not establish spoken VoiceOver, live routing or physical-device acceptance. See [task handoff](../../handoff/ios-route-variants.md) for the broad-suite baseline failures and exact limits.
