# Launch V1 scope — candidate review 2026-12-24

**Hold submission.** This candidate builds on `main` at `95be9a6` and includes
the signed-device WeatherKit work. Its release settings are deliberately
disabled until the public services and final build qualify.
This document supersedes the feature-boundary
parts of `CURRENT_RELEASE_CHECKLIST_2026-09-15.md`, `RELEASE_GATE_MATRIX.md` and
`RELEASE_BLOCKERS_V1.json` (their "keep disabled" dispositions described an earlier
reduced V1). Their evidence rules still apply.

See [the submission pack](APP_STORE_SUBMISSION_V1.md) for the current review
steps, store copy and pricing. Earlier dates below record prior decisions.

## Owner decision

| Feature | V1 | Today in Release (`Shared.xcconfig`, `ResearchDeployment.xcconfig` flowing into Release) |
| --- | --- | --- |
| AI planning (Gemini via backend) | **In** | Off: `RESEARCH_GUIDED_PLANNING_ENABLED`/`REMOTE_INTENT_ENABLED` false, `PRODUCTION_BACKEND_BASE_URL` empty |
| Payments (subscription) | **In** | Off: `SUPERWALL_ENABLED`/`MONETIZATION_ENABLED` false, keys and product IDs empty |
| Accounts / Sign in with Apple | **In**, optional (moved in 2026-12-22) | Off: `WANDERFUL_ACCOUNT_ENABLED`/`WANDERFUL_APPLE_SIGN_IN_ENABLED` false until the gates below pass |
| Route Guidance with background location | **In** | Compiled in; `location` background mode and When-In-Use string present; no physical acceptance |
| Route weather | **In** | Off: `ROUTE_WEATHER_ENABLED` false; moved to on-device WeatherKit, signed device check passed on December 21, TestFlight still open |
| Voice input (Apple Speech) | **In** | Compiled in; microphone/Speech strings present; no physical acceptance |

The current Release defaults cannot plan a route. The public planning host and
production paywall key are unset. The owner-only and personal test lanes must
never ship in a public build.

## Per-feature gates

### AI planning

Backend production admission (`backend/src/operations/productionConfiguration.js`)
requires, among others:

- Durable PostgreSQL for `APP_ATTEST_DATABASE_URL` with verified TLS, restricted
  access and the App Attest migrations. When `OUTDOOR_RESEARCH_PLANNING_ENABLED`
  and `OUTDOOR_EVIDENCE_PROVIDER_ENABLED` are false, their separate product,
  cancellation and evidence database URLs are not required. Run
  `node backend/scripts/check-public-lane-config.js` offline to exercise the
  example. For the actual candidate, the operator can run
  `node backend/scripts/check-public-lane-config.js --submission /path/to/private.env`
  from the repository root with a protected file kept outside the checkout.
  This additionally checks the bundle, build and Apple account configuration.
  Neither check contacts a provider or establishes live readiness.
- `TRAILMIND_RUNTIME_PROFILE=dynamic-research-v1`, `AI_PROVIDER=google`,
  `DYNAMIC_WEB_RESEARCH_ENABLED`, `LLM_FIRST_PLANNING_ENABLED`,
  `INTENT_PROVIDER_ENABLED`, `ROUTE_PROVIDER_ENABLED`, `DYNAMIC_RESEARCH_USER_AGENT`,
  App Attest App ID prefix/bundle/versions and the 24-hour cost windows.
- `PERSONAL_TEST_ENABLED` off for the public lane.

The public stage accepts the app's existing `web_and_map` request format and
returns explicit missing web coverage. Keep `DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED`
off. The experimental reader uses Search result links for automated page reads,
which [Google restricts](https://ai.google.dev/gemini-api/terms#grounding-with-google-search).
The public stage omits that path on initial plans and report rechecks. Gemini
planning, mapped place data, direct regional sources and quality review remain.
Check both supported and uncovered locations before launch.

Qualify the chosen public origin `https://api.getwanderful.app/` and App Attest
before filling in the deployment manifest and regenerating the app configuration.
The release contract describes the required launch build. Keep the prelaunch
defaults disabled until the public service is verified.

Recheck place coverage, provider quotas and freshness of any self-hosted place
data against the final deployment. Confirm the Gemini paid service for EEA,
UK and Switzerland, retention, age restrictions, cost ceilings and alerting.
Consent version 4 names Google Gemini, discloses the recipients, covers adjusting a
finished route and asks users to confirm they are at least 18. Verify revocation, retries and denial in TestFlight.

The routing candidate adds two hiking client features. Qualify its compatible
backend before distributing that client. The earlier backend rejects the new
feature names. Existing clients keep the original provider.

**Path service, updated 2027-01-02.** Hikes are planned with openrouteservice and
hosted map files, see [HIKING_PRODUCTION_V1.md](HIKING_PRODUCTION_V1.md). Runs,
rides, stroller and wheelchair hikes still use GraphHopper in code
(`hikingProviders.js`), whose free plan excludes commercial production use. They
move to openrouteservice, or are hidden at launch if that is not ready (owner
decision, 2027-01-02). The
published privacy pages still name GraphHopper only. They, the consent and the
review notes must name every service that is switched on before the public backend
goes live. The offline `--submission` check refuses a hiking service the pages do not
name; it does not know about the GraphHopper path for other activities.

### Payments

The app supports two mutually exclusive paths (`AppEnvironment.resolveMonetization`
rejects `MONETIZATION_ENABLED` together with `SUPERWALL_ENABLED`):

1. **Superwall** — `RouteAccessGate` registers placement `personal_route_preview`
   when a route is opened; planning and route cards stay free. This is the path the
   recent work targets.
2. **Native StoreKit** — `PremiumPaywallView` with weekly/annual product IDs,
   restore and manage-subscription buttons.

The [December 17 setup record](https://github.com/Piro-git/WANDERFUL/blob/602f4a8/docs/handoff/app-store-submission-v1.md)
and [December 22 onboarding record](../handoff/onboarding-redesign.md) supersede
the earlier disabled campaign. They record the Paid Apps Agreement, banking and
tax setup, the Wanderful Premium group, and both subscriptions with review
screenshots. Campaign 107450 uses paywall 302366 v4 and placement
`personal_route_preview`. Verify these records against the release build.

- `com.trailmind.app.premium.annual` costs USD 39.99/year with a seven-day
  trial for eligible subscribers. `com.trailmind.app.premium.weekly` costs
  USD 5.99/week without a trial. Both grant `wanderful_premium`. In euros it
  costs EUR 49.99/year and EUR 6.99/week. The yearly euro price was set by hand
  in 24 storefronts on December 31; Montenegro stays at EUR 39.99. Do not use
  Apple's "equalize" for the yearly plan. Always render the storefront price
  returned by Apple.
- Keep `MONETIZATION_ENABLED` false when enabling `SUPERWALL_ENABLED`.
  Verify both products in the same submission as version 1.0.
- Verify Restore purchases and Manage subscription under Profile on TestFlight.
- Paywall shows price, period, trial terms, Terms of Use (EULA) and Privacy links
  (Guideline 3.1.2).
- With the service unavailable, check reopening the claimed free route and an
  active subscriber’s route. For other routes, test error recovery and price retry
  without an automatic purchase. Test the actual gated campaign on TestFlight.
- Sandbox/TestFlight acceptance: purchase, cancel, restore, expiry, refund/revoke.
- App Privacy: Purchases (and any Superwall identifiers) declared.

### Accounts (optional, Sign in with Apple only)

The step sits at the end of onboarding and can be skipped with "Later"; no other
login provider in V1. The account stores no profile and no routes, so neither the
app nor the store text may promise sync or backup.

- Done: capability on `app.getwanderful.ios`, database tables with their own login,
  backend lane (`backend/docs/apple-account-lane.md`), in-app deletion with a fresh
  Apple confirmation (Guideline 5.1.1(v)).
- Included in this candidate are the Release entitlement and verifier, the
  linked User ID disclosure, guest access and account deletion instructions,
  and English and German policy edits. These edits still need publication.
- The [December 22 account handoff](../handoff/apple-account-backend.md)
  records the database and capability setup. Finish the Apple key setup in
  the protected deployment environment. Verify the public service before
  switching on both app flags. Test guest use, sign in, sign out, sign in
  again and deletion with a disposable account on a signed iPhone. Verify
  revocation, session removal, local route preservation and separate
  subscription management.

### Route Guidance with background location

- Physical-device acceptance: screen lock, app switch, pause/end, termination and
  manual resume, no network, battery over a long route.
- Background location is justified only while guidance runs (Guideline 2.5.4); keep
  the indicator and no Always authorization.
- Near-me planning also uses location once. Check denial, typed fallback, consent
  and the location disclosures in both languages.
- No offline-map or turn-by-turn safety claim in metadata.

### Route weather

Decided 2026-11-01: route weather uses **Apple WeatherKit on the device**
(`RouteWeatherClient`, `RouteWeatherPlan`). The earlier backend MET Norway path
(`backend/src/weather`) is no longer called by the app; its PostgreSQL cache was
not admissible for public load (`docs/handoffs/route-weather-fleet-20260930.md`).

- On `main`'s redesigned route detail the weather is the "Weather" tile under
  "Before you go"; it opens a sheet with the weather card. The card loads the forecast
  when it opens and a start exists; it makes no request before that.
- One start time per route: the Home "Plan for a date" choice is carried to the route
  detail and saved with the route; without one, the card offers Today / Tomorrow /
  next weekend day / Other time. Weather, local reports and the sunset tile use the
  same start; a forecast for another start is discarded.
- The forecast is for that start. WeatherKit samples start, halfway
  and finish by route distance; each trip hour uses the point the mapped pace reaches
  then. The card leads with one plain sentence (rain likely from about …, dry,
  showers possible), temperature range, notable gusts and high UV, then an hourly
  strip, sunset versus the planned finish, and per-point details. Thresholds describe
  forecast numbers only (likely ≥ 50 %, possible ≥ 25 %, gusts ≥ 40/60 km/h, UV ≥ 6).
- With a fresh forecast, `main`'s packing list (`PreparationRouteContext`) reads
  the WeatherKit hours: temperature range, sustained wind, hourly precipitation and
  where rain starts along the route. The branch's separate packing-hint section was
  dropped as redundant.
- Apple Weather mark and legal link are shown next to the data, as WeatherKit's
  attribution rules require.
- Only the three sampled coordinates, the trip window and a sunrise/sunset request
  for the start point reach Apple; the About data-flow list discloses this, and
  lists it only while `ROUTE_WEATHER_ENABLED` is on.
- `routeWeatherAvailable` now depends only on `ROUTE_WEATHER_ENABLED`, not on the
  backend. `Shared.xcconfig` keeps `ROUTE_WEATHER_ENABLED=false` as the fail-closed
  tracked default until launch configuration is turned on together with the privacy
  policy paragraphs. `TrailMindRelease.entitlements`, `scripts/release-contract.json`
  and `scripts/verify-release-artifact.sh` now require `com.apple.developer.weatherkit`
  and `ROUTE_WEATHER_ENABLED=true` for V1 release artifacts.
- The forecast tile, forecast sheet and packing highlights use a shared Apple
  Weather mark and legal link. Measurements without fresh source information
  are withheld.
- Signed device acceptance (2026-12-20/21, iPhone 17 Pro signed as `app.getwanderful.ios`
  with paid Apple Developer provisioning and `com.apple.developer.weatherkit`):
  verified live Apple WeatherKit forecast across start/halfway/finish (`1.57 s`,
  `hoursCount=4`, `pointsCount=3`, daylight sunrise/sunset present), verified live
  light and dark Apple Weather attribution marks (`Apple_Weather_blk_de_3X` and
  `Apple_Weather_wht_de_3X`) and legal link on both the weather card and route tile,
  verified Packing List context integration (`PreparationRouteContext`), verified
  offline/error recovery UI and outside-horizon boundary.
- Remaining before enabling `ROUTE_WEATHER_ENABLED=true` in the shipped launch build:
  publish both drafted weather paragraphs in `datenschutz.html` / `privacy.html` and
  reconcile App Privacy in App Store Connect (location sent to Apple for the forecast).
  Decide later whether to remove the unused backend weather endpoint and its
  `ROUTE_WEATHER_*` Vercel variables.

### Voice input

Physical acceptance: grant, deny, revoke, interruption, transcript entering the AI
consent flow. Confirm raw audio is handled only by Apple Speech. Check transcript
retention and any other audio processing against Apple’s App Privacy definitions.

## Shared gates

On 2026-12-16 the owner confirmed Apple Developer Program membership.
Apple registered `app.getwanderful.ios` with In-App Purchase. The owner confirmed
both WeatherKit settings on that identifier. The signed WeatherKit test is
documented above. The existing App Store Connect record and subscription status
are summarized in the [submission pack](APP_STORE_SUBMISSION_V1.md).

Remaining checks include the paid team in the distribution build, production
App Attest, age rating, export compliance, EU trader verification, publication
of final privacy and support copy, final archive privacy report, iPhone screenshots
of enabled features, TestFlight acceptance, provider rights, commercial hosting
and database availability. Verify the enabled plans and quotas before launch.

## Owner decisions 2026-11-01

1. Payments use **Superwall**; prices stay USD 39.99/year with a 7-day trial and
   USD 3.99/week (superseded by the 2026-12-06 decision below).
2. Route weather uses **Apple WeatherKit** (see above).
3. `claude/onboarding-v2` becomes the V1 onboarding, with the Sign in with Apple
   step hidden while accounts are deferred and the avatar step resolved before
   release (final artwork or no avatar step).

   Superseded 2026-12-22: the step is part of V1, see "Accounts" above.

## Owner decisions 2026-12-22

1. Accounts move into V1: Sign in with Apple only, optional, at the end of onboarding.
2. The paywall stays behind the first own route, which is free including Route
   Guidance. It opens with the second route.

## Owner decisions 2026-11-28

1. Route weather stays in V1 but is switched on only after the paid Apple Developer
   account exists (WeatherKit capability on the App ID). Until then the code ships
   behind `ROUTE_WEATHER_ENABLED=false`.
2. Everything that costs money is bought shortly before launch: Apple Developer
   Program, a GraphHopper plan that allows commercial production use (the free plan
   is not cleared for it), and the paid hosting tiers above.
3. GitHub stays on the free plan; changes are tested locally before each merge
   (`AGENTS.md`, "Test locally before every merge"). CI now runs on Linux.
4. Expanding the self-hosted OSM place copy beyond Lower Saxony, Saxony-Anhalt and
   Thuringia can wait until after launch; outside it the planner falls back to
   Geoapify, Wikidata and Overpass. The launch bar is "it works", not "complete".

## Owner decisions 2026-11-30

1. Terms of Use are Apple's Standard EULA
   (`https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`). Release
   sets `PRODUCTION_TERMS_OF_USE_URL` to it; the release contract and verifier
   require it, so the paywall and Profile show a Terms of Use link.
2. The in-app privacy link follows the interface language: German opens
   `https://getwanderful.app/datenschutz` (`WANDERFUL_PRIVACY_POLICY_URL`, the
   authoritative version), English opens `https://getwanderful.app/privacy`
   (`WANDERFUL_PRIVACY_POLICY_EN_URL`). This matches the per-localization Privacy
   Policy URL in App Store Connect (`app-store-v1/STORE_LISTING_V1_2026-11.md`).
3. Disclose the route attributes sent to the Superwall placement. The current
   set includes type, activity, distance, free-route status and, when available,
   ascent, duration and an abstract outline.

## Owner decisions 2026-12-06

- The annual plan stays at 39.99 with an eligible 7-day introductory trial.
  The weekly plan is now 5.99 without a trial. The original equal USD/EUR target
  was superseded by automatic price equalization on December 17. See Payments.
- The intended audience is adults 18 and up. Complete the age questionnaire
  accurately, apply the higher age override where needed and verify the provider
  requirements separately.
