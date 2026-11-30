# Superwall Profile and route access

- Branch `codex/superwall-profile-restore`
- Goal is to make subscriptions manageable from Profile and route access recoverable offline.
- Baseline is `origin/main` at `d323b6e`. This branch is independent of the Release marker work.

## Changes

- Profile offers localized restore and the App Store subscription-management sheet when Superwall is configured. Restore reports progress, success, no active purchase, or a recoverable failure.
- Route access uses Superwall's current or persisted active entitlement. When a paywall fails for a user without access, the app offers a retry for the same route. Saved routes continue to use their local detail destination.
- The route gate tests exercise entitlement checks, retry, cancellation, callback ordering, and restore outcomes. Both tracked monetization flags remain off for launch configuration.

## Verification

- Swift type checking passed for the changed app source against the pinned iOS Simulator SDK and Superwall package. The string catalog parses and the patch passes `git diff --check`.
- 2026-11-30 verification on this head with `origin/main` (`1a45d4e`) merged locally: full unit target 1,164 run, only the 3 known iOS Simulator 26.5 StoreKit failures; critical-path UI tests 52/52 (one case first timed out on an overloaded Mac and passed on rerun).
- Pre-merge reviews (Claude Opus, Claude Sonnet): merge, nothing blocking. Follow-ups applied afterwards: Superwall's own restore-failed alert is worded in the launch interface language (German or English) via `SuperwallConfiguration.options()`, passed at every `Superwall.configure` call; someone with active Premium is never told a restore failed; a non-gated paywall that fails to load no longer blocks the route.
- Still for the owner in Sandbox/TestFlight: purchase, cancel, restore with no purchase, restore offline, expiry and revoke. Superwall restore reads `Transaction.all` only and never calls `AppStore.sync()`; check restore on a freshly set-up phone.

## Owner launch work

- Create the subscription group and both products in App Store Connect. Confirm the annual 7-day trial and the agreed prices of USD 39.99 / EUR 39.99 yearly and USD 3.99 / EUR 3.99 weekly. Confirm the Paid Apps Agreement, tax, and banking setup.
- Connect App Store Connect in Superwall. Publish the paywall and enable `personal_route_preview` for its intended audience. Show localized price, billing period, trial and renewal terms, Terms of Use (EULA), and Privacy links.
- Run purchase, cancellation, restoration, expiration, and refund/revocation acceptance in Sandbox or TestFlight. Include a cold launch offline with an active cached entitlement, a saved route, and an interrupted paywall followed by retry.
