# Launch V1 scope — owner decision 2026-11-01, updated 2026-11-28

Status: **scope decided; release NO-GO until every gate below closes.**
Base reviewed: `main` @ `81ef09b`; the route weather section was re-checked against
`main` @ `1a45d4e` when it was merged (2026-11-28). This document supersedes the feature-boundary
parts of `CURRENT_RELEASE_CHECKLIST_2026-09-15.md`, `RELEASE_GATE_MATRIX.md` and
`RELEASE_BLOCKERS_V1.json` (their "keep disabled" dispositions described an earlier
reduced V1). Their evidence rules still apply.

## Owner decision

| Feature | V1 | Today in Release (`Shared.xcconfig`, `ResearchDeployment.xcconfig` flowing into Release) |
| --- | --- | --- |
| AI planning (Gemini via backend) | **In** | Off: `RESEARCH_GUIDED_PLANNING_ENABLED`/`REMOTE_INTENT_ENABLED` false, `PRODUCTION_BACKEND_BASE_URL` empty |
| Payments (subscription) | **In** | Off: `SUPERWALL_ENABLED`/`MONETIZATION_ENABLED` false, keys and product IDs empty |
| Accounts / Sign in with Apple | **Later** | Off — keep `WANDERFUL_ACCOUNT_ENABLED`/`WANDERFUL_APPLE_SIGN_IN_ENABLED` false |
| Route Guidance with background location | **In** | Compiled in; `location` background mode and When-In-Use string present; no physical acceptance |
| Route weather | **In** | Off: `ROUTE_WEATHER_ENABLED` false; moved to on-device WeatherKit, needs the App ID capability |
| Voice input (Apple Speech) | **In** | Compiled in; microphone/Speech strings present; no physical acceptance |

Today a Release build can build and launch but cannot plan a route: every
production service value is empty and the backend accepts only the personal test
lane. The personal test lane (`PERSONAL_TEST_*`, static bearer token) must never
ship in a public build.

## Per-feature gates

### AI planning

Backend production admission (`backend/src/operations/productionConfiguration.js`)
requires, among others:

- Durable PostgreSQL for `APP_ATTEST_DATABASE_URL`, `OUTDOOR_RESEARCH_DATABASE_URL`
  and `OUTDOOR_RESEARCH_CANCELLATION_DATABASE_URL`, with verified TLS and applied
  migrations. None is set on the Vercel production target today; the Supabase
  project "TrailMind" is paused and only "TrailMind Outdoor Staging V1" is active.
- `TRAILMIND_RUNTIME_PROFILE=dynamic-research-v1`, `AI_PROVIDER=google`,
  `DYNAMIC_WEB_RESEARCH_ENABLED`, `LLM_FIRST_PLANNING_ENABLED`,
  `INTENT_PROVIDER_ENABLED`, `ROUTE_PROVIDER_ENABLED`, `DYNAMIC_RESEARCH_USER_AGENT`,
  App Attest App ID prefix/bundle/versions and the 24-hour cost windows.
- `PERSONAL_TEST_ENABLED` off for the public lane.

App side: after HTTPS and App Attest verification, update the deployment
manifest and regenerate the app configuration. The release contract describes the
required launch build, while the checked-in defaults stay disabled.

Open engineering issues on `main`:

- CI "Release review" is red since 2026-10-27: nine planner fixture tests fail
  (`backtrackingFeedback`, `interactionMetrics`, `loopCircuitRevision`,
  `plannerFailureDiagnostics`, `routeCorrectionFeedback`, `routeFailureDiagnostics`),
  first failure `invalid_research_limits`.
- The daily "OSM places refresh" workflow fails with `HTTP 403 invalid_load_token`,
  so the self-hosted place copy the planner reads is going stale.

Owner/legal: Gemini paid tier for EEA/UK/CH users (verify current Google terms),
provider retention facts for the privacy policy, cost ceilings and alerting. The
in-app third-party AI consent (App Review Guideline 5.1.2(i)) already exists in
`HomeView`.

### Payments

The app supports two mutually exclusive paths (`AppEnvironment.resolveMonetization`
rejects `MONETIZATION_ENABLED` together with `SUPERWALL_ENABLED`):

1. **Superwall** — `RouteAccessGate` registers placement `personal_route_preview`
   when a route is opened; planning and route cards stay free. This is the path the
   recent work targets.
2. **Native StoreKit** — `PremiumPaywallView` with weekly/annual product IDs,
   restore and manage-subscription buttons.

Superwall dashboard state (2026-10-31): products `com.trailmind.app.premium.annual`
(USD 39.99/year, 7-day trial) and `…premium.weekly` (USD 3.99/week), entitlement
`wanderful_premium`; all three paywalls are drafts; the `personal_route_preview`
placement and audience are disabled; App Store Connect is not connected; the app is
marked not integrated.

Gates:

- Decided: Superwall, with the prices recorded under Owner decisions; keep
  `MONETIZATION_ENABLED` false (it conflicts with `SUPERWALL_ENABLED`).
- Create the subscription group and products in App Store Connect; Paid Apps
  Agreement, tax and banking active.
- Verify Restore purchases and Manage subscription under Profile on TestFlight.
- Paywall shows price, period, trial terms, Terms of Use (EULA) and Privacy links
  (Guideline 3.1.2).
- Decide offline behavior: `RouteAccessGate` currently refuses to open a route when
  the paywall cannot load.
- Sandbox/TestFlight acceptance: purchase, cancel, restore, expiry, refund/revoke.
- App Privacy: Purchases (and any Superwall identifiers) declared.

### Accounts (later)

Keep both account flags false. `claude/onboarding-v2` adds an optional Sign in with
Apple step; it must stay hidden while accounts are deferred. When accounts ship,
in-app account deletion (Guideline 5.1.1(v)) and the account migrations are
required.

### Route Guidance with background location

- Physical-device acceptance: screen lock, app switch, pause/end, termination and
  manual resume, no network, battery over a long route.
- Background location is justified only while guidance runs (Guideline 2.5.4); keep
  the indicator and no Always authorization.
- If near-me planning from `claude/onboarding-v2` ships, location is also used for
  planning: update `NSLocationWhenInUseUsageDescription`, the About disclosure,
  `PrivacyReleaseContentTests`, the privacy policy and App Privacy.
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
  backend. The flag stays `false` in tracked configuration until the paid team's
  App ID has the WeatherKit capability and App Service enabled. Debug requests
  `com.apple.developer.weatherkit`. Restore it in Release only with matching
  provisioning and updated release checks. The free
  Personal Team lane cannot use WeatherKit.
- Open review point before switching on: the tile shows a temperature range and
  rain or wind from WeatherKit without the Apple Weather mark; the mark and legal
  link are in the sheet. Check Apple's current attribution rules then.
- Acceptance: live forecast on a signed device build, light and dark attribution
  mark, offline/error state, App Privacy reconciliation (location sent to Apple
  for the forecast). Decide later whether to remove the unused backend weather
  endpoint and its `ROUTE_WEATHER_*` Vercel variables.

### Voice input

Physical acceptance: grant, deny, revoke, interruption, transcript entering the AI
consent flow. App Privacy must cover Audio Data handled by Apple Speech.

## Shared gates (unchanged)

Apple Developer team and signing (`DEVELOPMENT_TEAM` is empty), App Store Connect
record, age rating, export compliance, EU trader status, publishing the public
privacy policy / support / imprint pages (the app's links are set: see the owner
decisions of 2026-11-30), App Privacy from the signed archive's privacy report, 6.9-inch screenshots of the
enabled features only, TestFlight acceptance, and paid hosting where provider
terms require it (verify Vercel plan for commercial use, Supabase plan without
auto-pause).

## Owner decisions 2026-11-01

1. Payments use **Superwall**; prices stay USD 39.99/year with a 7-day trial and
   USD 3.99/week, and the same amounts in EUR (set per storefront in App Store
   Connect).
2. Route weather uses **Apple WeatherKit** (see above).
3. `claude/onboarding-v2` becomes the V1 onboarding, with the Sign in with Apple
   step hidden while accounts are deferred and the avatar step resolved before
   release (final artwork or no avatar step).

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
3. The privacy policy names every Superwall placement parameter sent when a route
   is opened: route type, length and whether the free first route was used
   (`free_route_used`).

## Findings to fix outside this scope

- `ReleaseSurfaceTruthTests.testRouteSuggestionsExposeOneCompleteOuterAccessibilityAction`
  fails on `main`: `PlanningViews.swift` no longer contains the route comparison
  accessibility summary it expects (changed with the Superwall route gate).
- About data-flow items render through `Text(String)` and are not in the string
  catalog, so the German interface shows them in English.
