# Landing page: Trail Buddy edition

Branch `codex/landing-trail-buddy`, based on `origin/main` at `a9b468f`.

## Goal

An English landing page in the new Wanderful design language that explains what the app does, why its routes are real (not AI-invented), and what users get, narrated by Trail Buddy and built from home-screen and route-screen components.

## State

- 2026-11-23 (support page): English `support.html` (contact, reporting a problem, common questions taken from the app's own help texts, subscriptions and refunds via Apple, deleting data) served at https://getwanderful.app/support, linked from the homepage footer and the legal pages' navigation (which now wraps on narrow phones). It is the App Store support URL. The 12-month App Attest prune is in backend PR #53; the app's privacy and support links point to `/datenschutz` and `/support` in branch `codex/app-public-links`.
- 2026-11-22 (live): website live at https://getwanderful.app (www redirects with 308). Vercel project `wanderful-site` (team piros-projects), Git-connected to this repo with root `wanderful-landing-trail-buddy/site`; the ignored-build command only builds this branch, and the production deployment was created from commit 04ec307 via the API. Pushes to this branch make preview deployments only; promote or redeploy to update production. Backend PR #52 merged: production backend now runs in fra1 (checked deployment regions and `x-vercel-id: fra1`, `/healthz` live). Privacy policy now says Frankfurt.
- 2026-11-22 (legal facts): owner facts filled in (Lüneburg address, phone, Kleinunternehmer so no VAT line, LfD Niedersachsen, Zoho Mail EU per MX records, Vercel hosting, paid Gemini tier, minimum age 16). Backend production region checked: iad1 (Washington, D.C.), stated in the policy. Remaining yellow items: self-host the font, Brevo open/click tracking off, Zoho and Superwall DPAs, and a 12-month prune of unused App Attest installation records (not implemented in the backend yet).
- 2026-11-22 (legal drafts): German `impressum.html` and `datenschutz.html` (with `legal.css`, system fonts, noindex, draft banner) next to the page, linked from the footer and the sign-up fine print. Privacy text built from the current app and backend: Vercel backend, Supabase Postgres (eu-central-1), Gemini API with Google Search, GraphHopper, Geoapify, Overpass/OSM, MET Norway, Wikimedia photos loaded by the app, Apple (MapKit, Speech, App Attest, Sign in with Apple, App Store), Superwall; profile sync is dormant in V1. Yellow placeholders need owner facts; not legally reviewed. Brevo list renamed to "Wanderful early access".
- 2026-11-22 (Brevo fix): the claude.ai preview blocks requests to sibforms.com, so the earlier fallback silently stored sign-ups in the Artifact database instead of Brevo. Removed that fallback; a blocked request now shows a link to the Brevo form. Brevo allows `Origin: null`, so the page opened as a local file reaches Brevo.
- 2026-11-22 (Brevo): both early access forms post to the owner's Brevo sign-up form with double confirmation (no API key, no backend change). Endpoint and cross-origin access checked with an invalid address only; a real sign-up still needs a test by the owner with their own address.
- 2026-11-22 (real route screen): the phone now shows the app's current route screen (`RouteDetailView` after PR #17: map hero with ridge, valley green, pills, stats tiles, elevation landscape, Day by day, Start Route) instead of the Results list. All nine switch states are real routes around the Zugspitze, routed with BRouter on OpenStreetMap; maps drawn from OpenFreeMap vector tiles plus Terrain Tiles shading (Apple Maps imagery avoided because Apple's terms don't clearly allow it in marketing). Footer credits updated. Tools in `wanderful-landing-trail-buddy/route-maps/`.
- 2026-11-22 (app preview): the phone mock now mirrors the app's real Results screen (from `docs/design/trail-buddy/screenshots/light-results.png`) instead of an invented layout, with labels taken from the app (Hiking, Trail running, Biking; Loop, Point to point, Multi-day; Distance, Time, Ascent). The map is an illustration, not Apple Maps.
- 2026-11-22 (phone demo): replaced the three-loop map and distance chips with an iPhone mock and two Apple-style switches (route type and activity), so the page shows loops, A to B and multi-day trips. Route types match `RouteType` in `AdventureModels.swift` (Loop, Point to point, Multi-day).
- 2026-11-22 (latest): "Your route" section redesigned as cards like "Hike it. Run it. Ride it.", with four new illustrated icons and much shorter copy. Card list styles are now scoped to `.way-body` so they don't leak into the embedded demo.
- 2026-11-22 (later): Reordered for value first (Your route, Along the way, Hike/run/ride, Before you go, then Behind the scenes research and Trust). New "Your route" section with a Start from here demo. Along the way now shows the Seebensee hike below the Zugspitze with three credited Commons photos instead of the Neustift test route. Pain copy rewritten around frustrations with other trail apps. Email forms now sit under a Wanderful-styled "Coming soon to the App Store" badge (no Apple logo).
- 2026-11-22: Added the "Hike it. Run it. Ride it." section (hikes and walks first, plus trail runs and bike tours, with custom illustrated icons) and an early access email form in the hero and finale. Bike types named on the page (road, gravel, touring, mountain, e-bike) match `bikeType`/`bikeAssist` in `AdventureModels.swift` on main.
- 2026-11-22: Along the way now comes before Research mode, as requested; nav and footer link both sections.
- Version 3 (2026-11-18): simplified in an Apple-style direction after feedback that version 2 was overstimulating. Seven calm sections instead of eleven: three pains instead of six, one research card with three steps, Along the way with the route stats, a static weather example with a packing checklist, three trust promises and a five-question FAQ. Removed the step-by-step planner, the route compare widget, the start-time slider, the wish flips and the sources grid.
- Version 2 (2026-11-18): rebuilt around user pains and the research mode, with examples from Grindelwald, Zermatt and Yosemite instead of lesser-known German towns.

- `wanderful-landing-trail-buddy/index.html` is complete and published as a private preview artifact.
- Independent of the older German page on `codex/wanderful-landing-page`.
- Facts on the page were checked against the source: GraphHopper on OpenStreetMap paths, MET Norway weather at three route points, Wikimedia Commons photos with credit, GPX export, Start from here, voice input, no saved location track during guidance, basemap needs connectivity.

## Verification

- 2026-11-23 (support page): support and Impressum rendered at 320 and 390 px (dark) and 375 px (light) in headless Chrome; navigation wraps, no horizontal overflow. `make_site.py` asserts that no `.html` link is left in the built pages.
- 2026-11-22 (real route screen): all nine route states rendered in headless Chrome (phone at 420 px window, 2x), the section at 1440 px and inside a 375 px frame, page in dark mode; no horizontal overflow at 375 or 320 px; inline script passes `node --check`; `route-maps/inject.py` reproduces `index.html` byte for byte. Not checked: real iPhone Safari, VoiceOver.
- 2026-11-22 (app preview): states rendered at 1440 px (light and dark) and 375 px; no horizontal overflow at 375 or 320 px; inline script passes `node --check`.
- 2026-11-22 (phone demo): each route type and activity rendered at 1440 px (light and dark) and 375 px; no horizontal overflow at 375 or 320 px; inline script passes `node --check`.
- 2026-11-22 (latest): rendered at 1440 px (light and dark) and 375 px; no horizontal overflow at 375 or 320 px after fixing grid minimum widths; inline script passes `node --check`.
- 2026-11-22 (later): rendered at 1440 px (light and dark) and 375 px; no horizontal overflow at 375 or 320 px; inline script passes `node --check`. Fixed research-card text inheriting light colour on the new dark band.
- 2026-11-22 version: rendered at 1440 px (light and dark) and 375 px; no horizontal overflow at 375 or 320 px; inline script passes `node --check`; the `waitlist` collection is empty and refused at the `interact` level for other people's entries. A real sign-up through the form was not tested.
- Version 3 rendered in headless Chrome at 1440 px (light and dark) and 500 px; no horizontal overflow at 375 or 320 px content width. Dark-mode weather icons fixed after review.
- Version 2 rendered in headless Chrome at 1440 px and 375 px (light and dark); no horizontal overflow at 360 or 315 px content width.
- Version 1 rendered in headless Chrome at 1440 px (light and dark) and at 375 px (light and dark); no horizontal overflow at 360 or 325 px content width.
- Inline script passes `node --check`.
- Not tested: real phone Safari, screen reader pass.

## Next

- Swap the badge for Apple's official Pre-order badge once pre-order is set up in App Store Connect.
- Before the app launch: merge backend PR #53 and switch on its nightly retention job (12-month prune of unused App Attest installation records, stated in the live privacy policy). Owner: set the Brevo form redirect to https://getwanderful.app/?confirmed=1, accept Zoho and Superwall DPAs, keep Brevo open/click tracking off, have the legal pages reviewed.
- (done 2026-11-22) Fill the legal placeholders (address, phone, VAT status, Bundesland, website host, Vercel region, Gemini tier, Superwall DPA, App Attest retention, minimum age, mailbox provider), self-host the Nunito font for the hosted site, turn off Brevo open/click tracking, then have both pages reviewed.
- Owner: verify getwanderful.app as sending domain in Brevo, set the confirmation redirect (page URL with `?confirmed=1`), test a real sign-up. Add Impressum and privacy policy (naming Brevo) before launch.
- Replace "Coming soon to iPhone" with the App Store link when available.
