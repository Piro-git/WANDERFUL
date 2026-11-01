# Launch V1 scope — owner decision 2026-11-01

Status: **scope decided; release NO-GO until every gate below closes.**
Base reviewed: `main` @ `81ef09b`. This document supersedes the feature-boundary
parts of `CURRENT_RELEASE_CHECKLIST_2026-09-15.md`, `RELEASE_GATE_MATRIX.md` and
`RELEASE_BLOCKERS_V1.json` (their "keep disabled" dispositions described an earlier
reduced V1). Their evidence rules still apply.

## Owner decision

| Feature | V1 | Today in Release (`Shared.xcconfig`, `release-contract.json`) |
| --- | --- | --- |
| AI planning (Gemini via backend) | **In** | Off: `RESEARCH_GUIDED_PLANNING_ENABLED`/`REMOTE_INTENT_ENABLED` false, `PRODUCTION_BACKEND_BASE_URL` empty |
| Payments (subscription) | **In** | Off: `SUPERWALL_ENABLED`/`MONETIZATION_ENABLED` false, keys and product IDs empty |
| Accounts / Sign in with Apple | **Later** | Off — keep `WANDERFUL_ACCOUNT_ENABLED`/`WANDERFUL_APPLE_SIGN_IN_ENABLED` false |
| Route Guidance with background location | **In** | Compiled in; `location` background mode and When-In-Use string present; no physical acceptance |
| Route weather | **In** | Off: `ROUTE_WEATHER_ENABLED` false; backend store blocked (see below) |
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

App side: set `PRODUCTION_BACKEND_BASE_URL` and `PRODUCTION_RESEARCH_ENABLED=true`
(`ResearchDeployment.xcconfig`), then update `scripts/release-contract.json`.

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

- Owner picks the path (recommended: Superwall, matching the route gate and the
  first-free-route onboarding on `claude/onboarding-v2`) and final prices/trial.
- Create the subscription group and products in App Store Connect; Paid Apps
  Agreement, tax and banking active.
- Superwall path: add "Restore purchases" and "Manage subscription" outside the
  paywall (Profile). Today they exist only in `PremiumPaywallView`, which the
  Superwall path does not use.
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

The backend uses MET Norway (`backend/src/weather`) through a PostgreSQL cache
that is not admissible as built (`docs/handoffs/route-weather-fleet-20260930.md`):

- its grants fail the frozen App Attest runtime-privilege admission check;
- the 128-entry cache is a closed-pilot limit (about 42 routes), not public capacity;
- it needs its own reviewed migration and monitoring.

Owner decision needed: rework that store for public load, or move route weather to
Apple WeatherKit (on-device, included call quota with the developer membership,
requires Apple Weather attribution), or ship weather in a follow-up release.

### Voice input

Physical acceptance: grant, deny, revoke, interruption, transcript entering the AI
consent flow. App Privacy must cover Audio Data handled by Apple Speech.

## Shared gates (unchanged)

Apple Developer team and signing (`DEVELOPMENT_TEAM` is empty), App Store Connect
record, age rating, export compliance, EU trader status, public privacy policy /
support / terms / imprint (`public-site` inputs are all `OWNER_INPUT_REQUIRED`),
App Privacy from the signed archive's privacy report, 6.9-inch screenshots of the
enabled features only, TestFlight acceptance, and paid hosting where provider
terms require it (verify Vercel plan for commercial use, Supabase plan without
auto-pause).

## Open owner decisions

1. Payment path (Superwall or native StoreKit), prices and trial.
2. Route weather approach (rework MET store, WeatherKit, or later).
3. Whether `claude/onboarding-v2` (first free route, near-me planning, avatars
   without final artwork, optional Apple sign-in) becomes the V1 onboarding.
