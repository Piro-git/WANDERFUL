# Task handoff: onboarding v2 as the V1 onboarding

- Task / branch: `codex/onboarding-v2-launch` (from `main` at `d323b6e`, later merged with `main` at `1a45d4e`)
- Status: ready for owner review (PR open, not merged)
- Last writer: local Mac agent; handed off to the owner for review
- Goal: Re-implement the unfinished `claude/onboarding-v2` work on current `main`
  as the V1 onboarding (owner decision 2026-11-01, `docs/release/LAUNCH_V1_SCOPE_2026-11.md`
  on `claude/launch-v1-scope`), without merging the stale branch.

## Completed and decisions

- **Flow (10 steps, 11 with accounts):** welcome → goal → experience → comfortable
  distance/time → company → interests (up to three) → trust/safety → online planning
  consent → location → (Sign in with Apple, hidden) → first route. Every question is
  optional; Skip on the welcome screen jumps to the first route.
- **First route:** the last screen prepares an editable wish from the answers
  (`OnboardingView.suggestedWish`) with a start of "Near me" (only when precise
  location is already allowed) or a typed place. Home plans it once
  (`AppModel.pendingFirstRoute`, `PlanFlowView.startPendingFirstRoute`). Near me reads
  the position once through the existing From here service and passes it as
  `pinnedStart`; without a position the planner asks for a start. "Look around first"
  finishes without planning.
- **Typed "near me" on Home:** `CurrentLocationAwareResolver` wraps the default
  location resolver so self-references ("me", "near me", "in meiner Nähe", …) use the
  device position instead of geocoding "me" (ISO ME = Montenegro). Without location it
  returns a start question (English and German).
- **Location step follows `privacy.md › Pre-alert screens`:** while the permission is
  undecided the screen has one button, "Continue", which opens the system prompt; no
  "Not now" and no Back. When-In-Use only; no Always request was added.
- **Avatar step: dropped.** The asset catalog has one Trail Buddy mascot (`wf.mascot`)
  and no final avatar set (`Avatar01`–`Avatar10` never landed). One mascot cannot be a
  choice, so placeholders would have shipped. The first-name field went with it: it was
  only shown on the hidden account step, and collecting it without use contradicts
  the data-minimisation rule.
- **Sign in with Apple:** ported, shown only when `WanderfulAccountAccess.make()`
  returns an account (both account flags true). Flags stay false. The old branch's
  change to request the email scope was **not** ported (accounts are deferred).
- **Not ported:** "the first opened route is free" in `RouteAccessGate` (owned by the
  parallel Superwall work and a pricing decision); the onboarding makes no free-route
  promise. Removed v2 copy that over-promised ("paths with water and shade",
  "no background tracking").
- **Persona** (`TrailPersona`: goals, experience, companions) stays in UserDefaults on
  the device; deleting/resetting the Trail Profile clears it.
- **Localization:** all new interface copy uses English keys in
  `Localizable.xcstrings` with German translations; the generated wish/prompt text is
  composed per language. New `InfoPlist.xcstrings` gives the location purpose in German.
- **Privacy texts:** `NSLocationWhenInUseUsageDescription`, `TrailMindPermissionCopy`,
  `scripts/release-contract.json`, the About "Device location" item and
  `PrivacyReleaseContentTests` now name planning near you / first route. The public
  privacy policy and App Store Connect App Privacy answers still need the same update
  (not done here).
- Files of the parallel agent: `TrailMindAboutContent.swift` (Profile folder) changed
  one sentence; `RouteAccessGate.swift`, `RouteDetailView.swift`,
  `SuperwallOnboardingClient.swift` untouched.

Screenshots (simulator, iPhone 17 Pro): `docs/handoff/onboarding-v2-launch/*.jpg`.

## Checks

Simulator iPhone 17 Pro, iOS 26.5, Xcode 26.5, Debug.

| Check | Branch | `main` baseline (PR #45, same head `d323b6e`) |
| --- | --- | --- |
| Debug build-for-testing | succeeded | succeeded |
| Unit tests (`TrailMindTests`) | 1,169 run: 1,163 passed, 3 skipped, 3 failed | 1,158 run: 1,153 passed, 2 skipped, 3 failed |
| Critical-path UI (`TrailMindCriticalPathUITests`) | 50/50 passed | 52/52 passed |
| Release simulator build (unsigned, generic simulator) | succeeded | succeeded (PR #45) |
| Release verifier self-tests (`scripts/test-release-artifact-verifier.sh`) | passed (63 cases) | — |

- The 3 unit failures are the known StoreKit simulator failures
  (`StoreKitCatalogTests`, two `StoreKitTransactionLifecycleTests`), same as main.
- Skips: the two opt-in live evaluations plus `BackendRouteClientTests.testOfflineHTTPContract`
  (runs only with its loopback fixture enabled).
- +11 unit tests: `OnboardingFirstRouteTests` (8) and `CurrentLocationResolutionTests` (3).
- UI: seven old onboarding cases (activity/route shape/avoidances, unknown/none recap)
  were replaced by five for the new flow, including a full run that plans the first
  route to suggestions and a German run.
- The main baseline numbers come from PR #45 on the same head; main was not re-run.
- After the tests, `origin/main` (`1a45d4e`, CI workflow and AGENTS.md changes only, no iOS files) was merged in; the Release build ran on that merge. Backend tests were not run: the PR touches no backend file.
- Not run: `TrailBuddyRemainingScreensUITests` (visual capture suite; screen list
  updated), physical-device check of the location prompt and near-me first route.

## Remaining and next action

- Owner review of the PR; decide the open points listed there (free first route,
  account email scope, App Privacy/privacy policy wording).
- Physical-device acceptance: location prompt, near-me first route with/without
  precise location, German permission text.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
