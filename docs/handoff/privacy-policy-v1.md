# Task handoff

- Task / branch: privacy policy for the V1 app / `codex/privacy-policy-v1` (PR #67)
- Status: review findings fixed; draft PR, not merged. Merging publishes
  getwanderful.app/datenschutz and /privacy from `site/`.
- Last writer: local Mac (Claude), 2026-11-30
- Goal: every sentence on the live legal pages is true for the app as it would
  ship today (main plus open PRs). Sentences that become true only after an owner
  action live in draft markup with a to-do and are stripped from the live pages.

## How drafts work

`make_site.py` removes `<p class="draft">…</p>` and `<li class="draft">…</li>`
(new) plus `<mark>(…)</mark>` notes. It then fails if a live legal page still
contains `<mark`, `class="draft"`, "kostenpflichtigen Zugang", "WeatherKit" or
"paid tier". `tools/check_site.py` repeats these checks on the generated
`/datenschutz`, `/privacy`, `/impressum` and `/support`, and fails if an English
page links to `/datenschutz` (except explicit `lang="de"` language links).

## Changes 2026-11-30 (German `datenschutz.html` authoritative, `privacy.html` kept identical in meaning)

1. Gemini: live text says Google processes the content to produce the answer and
   points to the Gemini API terms; the "paid tier, no training" sentence is a
   draft (to-do: activate paid tier, then publish).
2. Weather (WeatherKit) item is a draft list item; heading is now "Wege, Orte und
   Fotos" (to-do: publish when weather is on, rename heading back).
3. Brevo "no open/click tracking", Zoho DPA + EU data centre, Superwall DPA +
   transfer basis, and the transfer basis for Supabase/Superwall in section 7 are
   drafts with to-dos. Section 7 live text applies the DPF/SCC sentence only to
   Vercel, Google and Wikimedia (wording otherwise unchanged).
4. Apple as recipient: typed place names via MapKit local search
   (`NativeGeocodingService`), and the current position for naming the start
   (`MKReverseGeocodingRequest` in `StartFromHere.swift`). Location section fixed.
5. Server lookups verified on `origin/main` and added: Wikidata SPARQL/API and
   Wikimedia Commons (`wikidataAreaPlaces.js`, `wikidataPlaces.js`,
   `placeMedia.js`), GraphHopper geocoding with place names
   (`graphHopperGeocodingAdapter.js`), condition recheck (`conditionSources.js`,
   `regionalConditions.js`): DWD WFS and Nationalpark Harz ArcGIS (Esri) with the
   route bbox; Harz news and Innsbruck pages fetched without route data.
6. Google search suggestions: `DynamicWebResearchView` loads images from
   www.google.com / www.gstatic.com in a WKWebView, so the device IP reaches
   Google. Disclosed; the "my server does not send your IP" sentence stays (true).
7. Superwall onboarding attributes: `SuperwallOnboardingClient` is never
   instantiated on `main` or `codex/onboarding-v2-launch` (onboarding v2 is native;
   `ReleaseSurfaceTruthTests` asserts it), so no onboarding attributes reach
   Superwall. Instead disclosed the route-gate placement params `route_type` and
   `distance_km` (`RouteAccessGate.swift`, same in PR #65).
8. Supabase added to the US provider list.
9. Trail Profile: "not stored by me"; preferences are sent with each route request.
10. English links: homepage footer and both sign-up consent links → `/privacy`,
    `/privacy#list` (German homepage swaps to `/datenschutz`, `/datenschutz#liste`
    in `translate_body`); `support.html` nav, footer and body link; the three
    English guides. Fixed in sources/generator, `site/` regenerated.
11. Added Art. 13(2)(e) (providing data is voluntary; without it no route
    planning) and (f) (no automated decision-making incl. profiling), a separate
    boxed Art. 21 objection paragraph (`.notice` in `legal.css`), Brevo list
    retention "until you unsubscribe".
12. Store listing: English privacy URL `/privacy`; Premium text EN/DE now says
    first route free incl. Route Guidance, Premium from the second route, USD
    39.99/year with 7-day free trial, USD 3.99/week, purchase-sheet price,
    trial/auto-renew/cancel. Field lengths re-counted by script (all within limits).
13. Generator safety check as described above.

## Checks

- `python3 make_site.py site` and `python3 tools/check_site.py site`: pass
  (14 sitemap pages). Only legal pages, support, English homepage and English
  guides changed in `site/`; `de.html` unchanged.
- Live pages contain no `<mark`, `class="draft"`, "WeatherKit", "kostenpflichtig"
  or "paid tier"; English pages link `/datenschutz` only via `lang="de"` links.
- Negative tests: injecting "kostenpflichtigen Zugang" into the live
  `/datenschutz` and a `class="draft"` paragraph into `/privacy` make
  `check_site.py` fail.
- Not checked in a browser. No app build (HTML/Markdown/Python only).

## Open — owner

- Before merging: turn off Brevo open/click tracking or accept that the lead
  sentence "kein Tracking / no tracking" is not fully true for list emails.
- Activate the Gemini paid tier, then publish its draft paragraph.
- Conclude Zoho DPA and confirm EU storage; conclude Superwall DPA and confirm the
  transfer basis; confirm Supabase DPA/transfer basis. Then publish the drafts.
- Weather: publish the draft item when `ROUTE_WEATHER_ENABLED` is on.
- Store listing Premium text requires the first-route-free gate in the build.

## Open — lawyer (not changed here, as instructed)

- Legal basis for in-app online planning: Art. 6(1)(a) consent vs (b) contract.
- § 25 TDDDG analysis for Superwall SDK and App Attest.
- Wikimedia transfer basis wording (app loads images directly; not a processor).
- Retention periods for Gemini, Vercel and Superwall.
- Age statement 16+ in the policy vs expected 4+ App Store rating.
- OpenRouter production setting (if used, it must be named).
- Which entity signs the Brevo DPA.
- Whether the free Gemini tier's product-improvement use needs explicit
  disclosure while the paid tier is not active.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main is ahead by PR #66 (unrelated); not merged in.

## Final re-check, 2026-11-30

A third review (Claude Sonnet) confirmed the fixes and found three overstated live sentences, now corrected in German and English:
- The rate-limit IP value is an unsalted SHA-256, so it is described as a pseudonymised hash of the connection address, not as non-reversible.
- The transfer-basis sentence covers only Vercel and Google; Wikimedia photos and Google search suggestions are direct app connections under the providers' own terms.
- Superwall also receives the IP address.
- Gemini: the live text says plainly that the free tier is in use and that Google may use the content to improve its products. When the paid tier is active, publish the draft paragraph and remove that sentence.

Deploy path confirmed: Vercel project `wanderful-site` publishes `wanderful-landing-trail-buddy/site` from `main`; a merge that changes `site/` deploys to getwanderful.app automatically.
