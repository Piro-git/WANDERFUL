# Launch V1 scope — owner decision 2026-11-01, gates reviewed 2026-12-14

Status: **scope decided; release NO-GO until every gate below closes.**
Base reviewed: `main` @ `81ef09b`; the route weather section was re-checked against
`main` @ `1a45d4e` when it was merged (2026-11-28). This document supersedes the feature-boundary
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
| Route weather | **In** | Off: `ROUTE_WEATHER_ENABLED` false; moved to on-device WeatherKit, needs signed device validation |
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
  example. It cannot establish readiness of a deployed service.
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
Consent version 2 names Google Gemini, discloses the recipients and asks users to
confirm they are at least 18. Verify revocation, retries and denial in TestFlight.

### Payments

The app supports two mutually exclusive paths (`AppEnvironment.resolveMonetization`
rejects `MONETIZATION_ENABLED` together with `SUPERWALL_ENABLED`):

1. **Superwall** — `RouteAccessGate` registers placement `personal_route_preview`
   when a route is opened; planning and route cards stay free. This is the path the
   recent work targets.
2. **Native StoreKit** — `PremiumPaywallView` with weekly/annual product IDs,
   restore and manage-subscription buttons.

Dashboard checked 2026-12-12. Products `com.trailmind.app.premium.annual`
(USD 39.99/year, 7-day trial for eligible subscribers) and
`com.trailmind.app.premium.weekly` (USD 5.99/week, no trial) map to
`wanderful_premium`. Paywall 302366 version 4 is private. Campaign 107450
still targets the older 267685 with placement and audience disabled.
App Store Connect is disconnected.

Gates:

- Decided: Superwall, with the prices recorded under Owner decisions; keep
  `MONETIZATION_ENABLED` false (it conflicts with `SUPERWALL_ENABLED`).
- Create the subscription group and products in App Store Connect; Paid Apps
  Agreement, tax and banking active.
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
- Open: device receipt for sign in, sign out and delete; then the Release
  entitlement, `scripts/release-contract.json`, the artifact verifier and both flags
  in the launch build.
- With the flags on, update the submission pack (section 0 "No accounts", section 5
  "Not in V1", review notes "No account or sign-in", 5.1.1(v) row), the App Privacy
  answers (User ID: collected, linked, app functionality) and the privacy page.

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
both WeatherKit settings on that identifier. Signing, App Attest and real
WeatherKit responses still require verification on a device.

Remaining checks include selection of the paid team (`DEVELOPMENT_TEAM` is empty), App Store Connect
record, age rating, export compliance, EU trader status, verification of public
privacy policy, support and imprint pages (the app's links are set: see the owner
decisions of 2026-11-30), App Privacy from the signed archive's privacy report, 6.9-inch screenshots of the
enabled features only, TestFlight acceptance, and paid hosting where provider
terms require it (verify Vercel plan for commercial use, Supabase plan without
auto-pause).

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
  The weekly plan is now 5.99 without a trial. The intended amounts apply to USD
  and EUR. Verify storefront pricing and local billing language before release.
- The intended audience is adults 18 and up. Complete the age questionnaire
  accurately, apply the higher age override where needed and verify the provider
  requirements separately.
