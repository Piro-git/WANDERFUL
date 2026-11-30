# Task handoff

- Task / branch: free first route / `codex/free-first-route`
- Status: ready for review (draft PR)
- Last writer: local Mac agent; handed off for owner review
- Goal: owner launch decision: the first route is completely free, including
  Route Guidance. From the second, different route on, the paywall applies as before.

## Completed and decisions

- `TrailMind/Services/FreeRouteClaimStore.swift`: `FreeRouteClaimStoring` protocol,
  `KeychainFreeRouteClaimStore` (generic password, service
  `com.trailmind.app.route-access`, account `free-route-claim-v1`, not synchronizable,
  `AfterFirstUnlockThisDeviceOnly`; holds only the route UUID) and
  `InMemoryFreeRouteClaimStore` for tests. The Keychain survives reinstalling the
  app, so reinstalling does not reset the free route.
- `RouteAccessGate.open`: active entitlement → open (no claim). Unenforced (no
  Superwall key, UI automation) → open, the claim is never read or written.
  Otherwise: claimed id == route id → open; no claim yet → save the claim, then
  open without Superwall; any other route → the unchanged Superwall flow.
  The claim is written only on the path that opens the route, never when the
  paywall is shown or declined. If the Keychain cannot be read or written, the gate
  falls back to the paywall (no second free route through a storage error) and
  retries the read on the next open. Threading is unchanged (`MainActor.assumeIsolated`
  in the SDK callbacks).
- The placement now also sends `free_route_used` (true when a free route is already
  claimed). Nothing in the app depends on how the dashboard uses it.
- `RouteSuggestionsView` shows "Your first route is free, including Route Guidance."
  (DE: "Deine erste Route ist kostenlos, inklusive Routenführung.") only while the
  gate is enforced, the claim is readable and unused, and no entitlement is active.
- A route re-planned later gets a new id and counts as a new route. Saved routes
  keep their id.

### Every gate found and how the free route passes

1. `RouteSuggestionsView.openThroughGate` → `RouteAccessGate.open` (the only blocking
   gate): handled as above.
2. `RouteSuggestionCardRow` NavigationLink fallback (no gate in the environment or
   no parent destination): ungated, unchanged.
3. Saved (`SavedRoutesView`) and Home recents (`HomeView.recentRoutes`) open
   `RouteDetailView` directly: ungated today, so the saved free route reopens after
   a restart. Note: this is true for every saved route, not only the free one; that
   is existing behavior and was left unchanged.
4. Route Guidance (`RouteDetailView` "Start Route" → `activeGuidance` →
   `RouteGuidanceView`): not gated; the only conditions are guidance eligibility and
   blocking local-condition notices.
5. Native StoreKit `PremiumAccessStore` (`recordVerifiedRouteViewed`,
   `canOfferPremium`, `PremiumInvitationView`, `PremiumPaywallView`): an optional,
   non-blocking invitation card in route detail; it never blocks a route or guidance.
   It is used only when `MONETIZATION_ENABLED` is on (exclusive with Superwall, off
   for V1). Unchanged.
6. Superwall onboarding placement (`SuperwallOnboardingClient`): does not gate
   routes; its dashboard content is outside the app.

No existing in-app copy said every route needs Premium; only the hint was added.

## Checks

Local Mac, iOS Simulator (Debug), `-parallel-testing-enabled NO`, one build at a time:

- `TrailMindTests/RouteAccessGateTests` + `PremiumAccessTests` +
  `PlanningAccessibilityIdentifierTests`: 39 tests, 0 failures (17 gate tests
  including 8 new free-route tests, 21 premium, 1 identifier contract).
- `TrailMindUITests/TrailMindCriticalPathUITests`: 50 tests, 0 failures.
- Not run: full unit suite, Release simulator build (skipped: free disk reached the
  4 GiB limit), physical device and Superwall sandbox acceptance (the placement and
  paywalls are still drafts/disabled in the dashboard).

## Remaining and next action

- Owner: in the Superwall dashboard, keep the `personal_route_preview` campaign
  gated for everyone (the app decides the free route), optionally show paywall copy
  such as "You've used your free route" (you may filter on `free_route_used`), and
  check that onboarding/paywall copy does not promise that every route needs Premium.
- Sandbox/TestFlight: first route opens without a paywall, guidance starts, the
  second different route shows the paywall, the first one reopens after relaunch
  (from Saved or Recents). After a reinstall, saved routes are gone but the claim
  stays, so no new free route is granted; this is intended. Plan a fresh device or
  Apple ID per first-route test, because the claim cannot be reset.
- Owner decisions confirmed by review: opening any route card uses the free route
  (the hint says "The first route you open is free"); someone who subscribed and
  lapsed never used the claim, so they get one free route afterwards; a lapsed
  subscriber keeps opening routes saved while subscribed (unchanged from main).

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
