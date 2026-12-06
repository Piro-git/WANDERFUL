# App Review preparation

- Branch `codex/app-review-prep` with `origin/main` merged through `09f62ef` (PR #80).
- Draft PR #84. Local pre-merge verification is complete.
- Scope comes from section 6 and owner questions 5 and 6 of the [V1 submission pack](https://github.com/Piro-git/WANDERFUL/pull/82).

## Changes

- Profile only shows the Account section when `WanderfulAccountAccess.make()` returns account access. Onboarding uses the same factory for Sign in with Apple. The existing row, destination, header and footer return when account access is configured. Removed the unused unavailable-state translation and added a regression UI test that checks Profile through the language setting. [Profile view](../../TrailMind/Views/Profile/ProfilePreferencesView.swift#L88) · [Onboarding host](../../TrailMind/Views/Onboarding/SuperwallOnboardingHost.swift#L56) · [UI test](../../TrailMindUITests/TrailBuddyRemainingScreensUITests.swift#L59)
- The app privacy manifest and release contract declare Precise Location and Other User Content for App Functionality, both unlinked and with tracking off. The tracked and built manifest tests check all three data types, and the verifier fixtures cover a stale manifest missing the new declarations. [Privacy manifest](../../TrailMind/PrivacyInfo.xcprivacy) · [Release contract](../../scripts/release-contract.json)
- When online planning is enabled, the remote intent request encodes the user's prompt. The route-planning client POSTs JSON to Wanderful's `/api/llm-plan-route` with the prompt and a precise `anchor` latitude and longitude for the selected, pinned or resolved start. Point-to-point requests also send the end coordinates. [Remote intent request](../../TrailMind/Services/IntentParsingFoundation.swift#L189) · [Start selection](../../TrailMind/ViewModels/PlannerViewModel.swift#L2087) · [Planning POST](../../TrailMind/Services/DynamicResearchPlanningClient.swift#L265) · [Planning payload](../../TrailMind/Services/DynamicResearchPlanningClient.swift#L420)
- `ITSAppUsesNonExemptEncryption` is Boolean `false` in the app Info.plist. Source review found production HTTPS via `URLSession`, CryptoKit SHA-256 for request binding, and P-256 signatures in the owner test lane. The app code has no custom encryption of user data. Supabase Auth uses the `Crypto` product, which forwards to Apple CryptoKit on iOS. The verifier rejects a missing key, Boolean `true`, or a string value. [App Info.plist](../../Configuration/TrailMind-Info.plist) · [HTTPS configuration](../../TrailMind/Services/AppEnvironment.swift#L603) · [App Attest hashing](../../TrailMind/Services/AppAttestService.swift#L162) · [Owner test signer](../../TrailMind/Services/OwnerAccessProof.swift#L41) · [Pinned Supabase package](https://github.com/supabase/supabase-swift/blob/21d3aaf21ee98f41611f9f75070489fc8b23d882/Package.swift#L80-L88) · [Pinned Swift Crypto implementation](https://github.com/apple/swift-crypto/blob/47d3869a7291f085c1fb9fb1e6d3b97a793f45c6/README.md#implementation) · [Apple export compliance guidance](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations)

## Superwall route preview contract

The app registers the `personal_route_preview` placement with these parameters.

| Parameter | Type and value |
| --- | --- |
| `route_type` | String. Existing `TrailRouteType.rawValue`. |
| `distance_km` | Number. Existing distance in kilometres. |
| `free_route_used` | Boolean. Existing free-route claim state. |
| `activity` | String. The exact `ActivityType.rawValue` is `Hiking`, `Biking`, or `Trail running`. |
| `ascent_m` | Integer. Total ascent, already rounded to metres by the route model. Omitted when unknown. The model also uses zero for unavailable ascent, so zero is sent only with a complete elevation path. |
| `duration_min` | Integer. Route duration rounded to the nearest whole minute. Omitted when unknown. |
| `route_shape` | String. Space-separated integer pairs, e.g. `0,1000 1000,1000 1000,0`. Up to 64 evenly sampled points in route order, retaining the first and last. The local equirectangular projection fits uniformly and centrally inside a 0–1000 square with north at the top. Omitted for fewer than two points or invalid coordinates. |

The shape contains only normalized drawing coordinates. These parameters contain no raw latitude, longitude, place names, route IDs, or elevation profile. The privacy policy's Superwall section may need one clause, “route length, climb and an abstract route shape without location.”

## Checks

Checks ran on an iPhone 17 Pro with iOS Simulator 26.5. Xcode ran serially through `caffeinate -dimsu` with `-parallel-testing-enabled NO`, after checking for an idle Xcode queue, AC power, load below 15 and at least 3.5 GB free. The disk guard remained active during each run.

| Check | PR #84 | `origin/main` at `09f62ef` |
| --- | --- | --- |
| `zsh scripts/test-release-artifact-verifier.sh` | 69 fixture cases plus stale-report recovery passed | 65 fixture cases plus stale-report recovery passed |
| Debug simulator `build-for-testing` | Passed | Passed |
| Full `TrailMindTests` | 1,243 passed, 3 skipped, 3 known StoreKit failures. All six new paywall tests passed. | 1,237 passed, 3 skipped, the same 3 StoreKit failures |
| `TrailBuddyRemainingScreensUITests` | 11 passed in chunks of 10 and 1 | — |
| `TrailMindCriticalPathUITests` | 50 passed across five chunks of 10, including the solo rerun below | — |
| Release simulator build | Passed | Passed |
| `zsh scripts/verify-release-artifact.sh simulator-app <app>` | Passed | Passed |

- Critical-path chunk 1 passed 9 of 10. `testGermanOnboardingShowsLocalizedChoicesAndWish` failed at the transition to the first question and passed its solo rerun. Chunks 2–5 each passed 10 of 10 on the first attempt.
- The three matching StoreKit failures were `StoreKitCatalogTests.testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions` (bundled catalog unavailable), `StoreKitTransactionLifecycleTests.testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess` (`notEntitled`), and `StoreKitTransactionLifecycleTests.testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration` (`notEntitled`).
- Before PR #80 merged, the first Debug build passed and the unit run recorded 1,202 passes, 3 skips and 4 failing cases. The additional case expected only Device ID in the tracked and built privacy manifests. Updated it to verify Device ID, Precise Location and Other User Content, then rebuilt and reran the unit suite (1,203 passes, 3 skips, the same 3 StoreKit failures). Repeated the full verification above after merging PR #80.
- Swift parsing, an isolated Swift route-shape and parameter harness, plist and JSON validation, and `git diff --check` passed. Removed the result bundles and derived data and confirmed the simulator was shut down.

## Continuation

Use the parameter contract above for the Superwall paywall. Confirm linked encryption implementations against the signed archive before submitting, as documented in the V1 submission pack.
