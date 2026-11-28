# Task handoff

- Task / branch: privacy policy for the V1 app / `codex/privacy-policy-v1`
- Status: in review; merging publishes getwanderful.app/datenschutz
- Last writer: local Mac, 2026-11-28
- Goal: make the German privacy policy match the V1 app's real data flows.

## Changes (`wanderful-landing-trail-buddy/datenschutz.html`, regenerated `site/`)

- Weather: Apple WeatherKit on the device (three route points and the trip
  window, sunrise/sunset at the start) instead of MET Norway via the server.
  To-do note: remove the item if the app ships before weather is switched on.
- Photos: Wikidata and Wikimedia Commons are queried directly by the app with
  place IDs, file names and, for nearby photos, route points rounded to about
  100 m (`WikimediaCommonsNearbyPhotoSearch`).
- Maps: the app asks Apple for the time zone of the route start
  (`RouteDetailView.resolveRouteTimeZone`).
- Location: also used once for "near you" and the first route after onboarding
  (onboarding v2, `codex/onboarding-v2-launch`).
- Accounts: V1 has none, so the Sign in with Apple section is replaced by
  "Kein Konto nötig" and account retention is removed.
- Gemini: to-do note that the paid tier must be active before launch, because
  the text already says it is.

- English translation `privacy.html` → getwanderful.app/privacy (German version
  applies if they differ); the English footer "Privacy" link, sitemap and
  `llms.txt` point to it; the pages link to each other.
- Legal headings may wrap and hyphenate (`legal.css`): "Datenschutzerklärung" in
  the 32 px heading was wider than a 320 px screen. Not checked in a browser.

To-do notes (`<mark>`) are removed from the live page by `make_site.py`.

## Checks

- `python3 make_site.py site`: only `datenschutz.html` changes.
- `python3 tools/check_site.py site`: passed.
- The live page contains no `<mark>` notes.

## Open

- Legal review by a qualified person; owner to-dos still marked: Brevo tracking
  off, Zoho DPA, Superwall DPA and US transfer basis, Gemini paid tier.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
