# Task handoff

- Task / branch: launch V1 scope / `claude/launch-v1-scope`
- Status: in progress
- Last writer: local; handed off
- Goal: record the owner's V1 feature decisions and implement the resulting launch work.

## Completed and decisions

- Owner decisions 2026-11-01: AI planning, Superwall payments (USD 39.99/year with
  7-day trial, USD 3.99/week, same amounts in EUR), background Route Guidance,
  route weather via Apple WeatherKit and voice are in V1; accounts later;
  `claude/onboarding-v2` becomes the V1 onboarding with Sign in with Apple hidden.
- `docs/release/LAUNCH_V1_SCOPE_2026-11.md` records the gates per feature;
  `AGENTS.md` points to it.
- Route weather moved from the backend MET Norway endpoint to on-device WeatherKit:
  `RouteWeatherPlan` (pure sampling/window/summary logic), `RouteWeatherClient`
  (WeatherKit), Apple Weather mark and legal link on `RouteWeatherCard`, About
  data-flow item, WeatherKit entitlement in Debug and Release, and
  `routeWeatherAvailable` no longer depends on the backend. `ROUTE_WEATHER_ENABLED`
  stays false until the App ID has the WeatherKit capability.

## Checks

- Focused simulator tests `RouteWeatherTests`, `AppEnvironmentTests`,
  `PrivacyReleaseContentTests`: 45 executed, 0 failures on the final source.
- Release simulator build succeeded; `verify-release-artifact.sh simulator-app`
  fails only the four expected unsigned-signature checks.
- `ReleaseSurfaceTruthTests.testRouteSuggestionsExposeOneCompleteOuterAccessibilityAction`
  fails, also on `main` (unrelated, recorded in the scope document).
- Not run: live WeatherKit forecast (needs a paid-team signed build), full unit
  and UI suites, backend tests.

## Remaining and next action

1. Integrate `claude/onboarding-v2`: hide the Apple sign-in step, resolve the
   avatar step, update the location purpose string and privacy copy for near-me planning.
2. Superwall: restore/manage subscription outside the paywall, offline behavior
   of the route gate.
3. Fix red CI planner tests, the accessibility test above and the OSM refresh token.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
