# App Review preparation

- Branch `codex/app-review-prep` from `origin/main` at `f9de8bc`.
- Status is ready for source review and queued iOS verification.
- Scope comes from section 6 and owner questions 5 and 6 of the [V1 submission pack](https://github.com/Piro-git/WANDERFUL/pull/82).

## Changes

- Profile only shows the Account section when `WanderfulAccountAccess.make()` returns account access. Onboarding uses the same factory for Sign in with Apple. The existing row, destination, header and footer return when account access is configured. Removed the unused unavailable-state translation and added a regression UI test that checks Profile through the language setting. [Profile view](../../TrailMind/Views/Profile/ProfilePreferencesView.swift#L88) · [Onboarding host](../../TrailMind/Views/Onboarding/SuperwallOnboardingHost.swift#L56) · [UI test](../../TrailMindUITests/TrailBuddyRemainingScreensUITests.swift#L59)
- The app privacy manifest and release contract declare Precise Location and Other User Content for App Functionality, both unlinked and with tracking off. The release verifier fixtures cover a stale manifest missing the new declarations. [Privacy manifest](../../TrailMind/PrivacyInfo.xcprivacy) · [Release contract](../../scripts/release-contract.json)
- When online planning is enabled, the remote intent request encodes the user's prompt. The route-planning client POSTs JSON to Wanderful's `/api/llm-plan-route` with the prompt and a precise `anchor` latitude and longitude for the selected, pinned or resolved start. Point-to-point requests also send the end coordinates. [Remote intent request](../../TrailMind/Services/IntentParsingFoundation.swift#L189) · [Start selection](../../TrailMind/ViewModels/PlannerViewModel.swift#L2087) · [Planning POST](../../TrailMind/Services/DynamicResearchPlanningClient.swift#L265) · [Planning payload](../../TrailMind/Services/DynamicResearchPlanningClient.swift#L420)
- `ITSAppUsesNonExemptEncryption` is Boolean `false` in the app Info.plist. Source review found production HTTPS via `URLSession`, CryptoKit SHA-256 for request binding, and P-256 signatures in the owner test lane. The app code has no custom encryption of user data. Supabase Auth uses the `Crypto` product, which forwards to Apple CryptoKit on iOS. The verifier rejects a missing key, Boolean `true`, or a string value. [App Info.plist](../../Configuration/TrailMind-Info.plist) · [HTTPS configuration](../../TrailMind/Services/AppEnvironment.swift#L603) · [App Attest hashing](../../TrailMind/Services/AppAttestService.swift#L162) · [Owner test signer](../../TrailMind/Services/OwnerAccessProof.swift#L41) · [Pinned Supabase package](https://github.com/supabase/supabase-swift/blob/21d3aaf21ee98f41611f9f75070489fc8b23d882/Package.swift#L80-L88) · [Pinned Swift Crypto implementation](https://github.com/apple/swift-crypto/blob/47d3869a7291f085c1fb9fb1e6d3b97a793f45c6/README.md#implementation) · [Apple export compliance guidance](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations)

## Checks

- `zsh scripts/test-release-artifact-verifier.sh` passed 69 isolated command cases plus stale-report recovery.
- Pending in the Mac queue
  1. Debug simulator build and unit tests.
  2. `TrailBuddyRemainingScreensUITests`.
  3. `TrailMindCriticalPathUITests`.
  4. Release simulator build, then `scripts/verify-release-artifact.sh simulator-app <Release simulator .app>`.

## Continuation

Fetch `codex/app-review-prep` for the queued checks and keep the PR in draft while they are pending. Confirm linked encryption implementations against the signed archive before submitting, as documented in the V1 submission pack.
