# Landing page: Trail Buddy edition

Branch `codex/landing-trail-buddy`, based on `origin/main` at `a9b468f`.

## Goal

An English landing page in the new Wanderful design language that explains what the app does, why its routes are real (not AI-invented), and what users get, narrated by Trail Buddy and built from home-screen and route-screen components.

## State

- `wanderful-landing-trail-buddy/index.html` is complete and published as a private preview artifact.
- Independent of the older German page on `codex/wanderful-landing-page`.
- Facts on the page were checked against the source: GraphHopper on OpenStreetMap paths, MET Norway weather at three route points, Wikimedia Commons photos with credit, GPX export, Start from here, voice input, no saved location track during guidance, basemap needs connectivity.

## Verification

- Rendered in headless Chrome at 1440 px (light and dark) and at 375 px (light and dark); no horizontal overflow at 360 or 325 px content width.
- Inline script passes `node --check`.
- Not tested: real phone Safari, screen reader pass.

## Next

- Replace "Coming soon to iPhone" with the App Store link when available.
- Decide on hosting (no deployment was made).
