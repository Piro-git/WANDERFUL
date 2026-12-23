# Task handoff: Wanderful CI onboarding redesign

- Task / branch: `codex/onboarding-redesign` (`origin/main` at `74a2208` merged in)
- Status: ready for owner review, not merged. Backend part: `docs/handoff/apple-account-backend.md` (PR #130)
- Last writer: local Mac agent
- Goal: Replace the generic form-like onboarding look with authentic Wanderful CI (Trail Buddy, tactile ink-framed stickers, hand-sketched multi-color icons), add intuitive page-to-page swiping, and make building a personal Trail Profile feel fun, personal, and high-converting while preserving every privacy, truthfulness, and accessibility invariant.

## Completed and decisions

- **Hand-sketched Wanderful icon set & scenes (`TrailMind/Views/Onboarding/OnboardingIllustrations.swift`):**
  - Replaced repeated cropped `wf.home.scene` banners and monochrome SF Symbols with custom SwiftUI `Canvas` hand-sketched illustrations in Wanderful's fineliner ink + field-guide color palette, each sitting in an adaptive tinted medallion so icons pop in both Light and Dark Mode.
  - Page 5 of 9 (`interests` / "Dein Geschmack"): all 8 requested experiences (`Views`, `Forest`, `Quiet nature`, `Waterfalls`, `Peaks`, `Lakes`, `Huts`, `Landmarks`) now have distinct hand-sketched multi-color icons, concise descriptive subtitles, a 3-slot live Taste Collector pill bar, and Wanderful's signature dashed sand selection sticker with sun-gold checkmark stamps.
  - Pages 2, 3, 4, 6, and 8 also use matching hand-sketched badges (experience progression from seedling to alpine peaks, distance/time tier icons, companion illustrations including hiking pack, camp mugs, big+small boots, trail dog, tent+campfire, trust icons, and location benefit icons).
  - Page 1 (`welcome`): full uncropped Wanderful mountain scene with Trail Buddy standing on the path + 3 sketched preview chips (`Your pace`, `Your taste`, `First route`) + tactile Wanderful Sun-Gold CTA (`>10:1` ink contrast in Light, Dark, and High Contrast).
  - Page 3 (`distance`): interactive `OnboardingComfortLandscape` that smoothly morphs peak height, snow cap/flag, sun arc (Time mode), dashed trail length, and Trail Buddy's position as options are tapped or units switch between km and hours.
  - Page 8 (`location`): dedicated hand-drawn `OnboardingDoorstepScene` illustrating a trailhead starting from the front door while preserving Apple's pre-alert screen constraints (no Back button, no swipe-past, single CTA opening the system prompt).
  - Sign in with Apple step (`.account`, gated behind `WANDERFUL_ACCOUNT_ENABLED` + `WANDERFUL_APPLE_SIGN_IN_ENABLED`): upgraded to the same Wanderful CI aesthetic with `OnboardingBuddyNote`, `OnboardingProfilePassportCard` (when stamps exist at non-accessibility sizes), two bespoke hand-sketched icons (`.profileKey` brass key with forest tag & `.faceIdPass` friendly Face ID corner frame), and a 58 pt capsule `SignInWithAppleButton` honoring Apple HIG light/dark contrast while keeping `"Later"` optional. Added DEBUG-simulator review hook in `TrailBuddyReviewView` (`--trailbuddy-review-screen onboarding-account`).
- **Personal Trail Profile narrative (`OnboardingComponents.swift`, `OnboardingView.swift`):**
  - Redesigned `OnboardingProgressRoute` as a scenic meadow trail where Trail Buddy advances toward a summit flag (with tap-to-go-back on earlier steps).
  - Added `OnboardingLiveProfileStrip` on steps 2–5 so chosen preferences appear live as colored profile stamps (omitted automatically at Accessibility XXXL sizes).
  - Added reactive Trail Buddy speech-bubble notes (`OnboardingBuddyNote`) on Companions and Trust.
  - Added `OnboardingProfilePassportCard` on Page 9 (`firstRoute`) summarizing the built Trail Profile right above the prepared first-route wish.
  - Unified Page 7 (`onlinePlanning`) service sticker cards with numbered badges and equal baseline height.
- **Intuitive page-to-page swiping (`OnboardingView.swift`):**
  - Implemented horizontal paging with `ScrollView(.horizontal)` + `LazyHStack` + `.scrollTargetBehavior(.paging)` + `.scrollPosition(id:)` (keeping `.accessibilityHidden(index != selectedPage)` so offscreen pre-buffered pages stay hidden from VoiceOver and XCUITest, and keeping an `.opacity` cross-fade path when `accessibilityReduceMotion` is enabled).
  - `OnboardingView.validatedSwipeDestination(...)` prevents accidental swipes past undecided Online Planning consent, Sign in with Apple, or the Location pre-alert screen, and routes swipe-right after Welcome Skip cleanly back to Welcome.
  - `GatedPagingBehavior` (2026-12-23) applies that rule where the scroll view picks its resting page. Before, the page was sent back after the fact, and a quick flick on the consent page could skip the decision (no consent was stored; the app still asked before the first route).
- **Localization (`TrailMind/Localizable.xcstrings`):**
  - Added 27 natural German translations for all new subtitles, profile stamps, companion notes, landscape captions, account buddy note, and passport copy (verified by `OnboardingFirstRouteTests.testPersonaCopyHasGermanTranslations`).
- **Tests:**
  - Extended `OnboardingFirstRouteTests` with German localization coverage for new strings (including the `.account` step buddy note) plus consent, location and account gate unit tests.
  - Added `TrailMindCriticalPathUITests.testOnboardingSupportsPageToPageSwiping` verifying real forward and backward swiping across onboarding pages.
  - Added `testOnboardingSwipesCannotSkipConsentOrLocation` (slow and quick swipes) and `testSwipingBackAfterSkipReturnsToWelcome`.

- **Account step and paywall, 2026-12-22:**
  - Owner decisions (recorded in `docs/release/LAUNCH_V1_SCOPE_2026-11.md`): paywall stays behind the first own route, which is free including guidance; Sign in with Apple only, optional, at the end of onboarding.
  - Truthful account copy: the account stores no profile and no routes, so the step no longer promises to keep or restore them. The in-app privacy text gained an account item (shown only when accounts are on).
  - `AccountService`: a session the server no longer knows (401) signs out locally instead of leaving the user stuck; deletion then asks for a new sign-in.
  - Fixed: a second tap on Continue while the location prompt was still loading moved two pages and skipped the account step (`moveForward(from:)`).
  - Personal phone lane now builds as `app.getwanderful.ios` with the Sign in with Apple entitlement, the real Superwall paywall and both account flags. Shared and Release flags are unchanged (accounts and payments off).

## Checks

Simulator iPhone 17 Pro, iOS 26.5, Xcode 26.5, worktree on `codex/onboarding-redesign` (`4cabc8b` base):

- Latest commit (`Sign in with Apple` onboarding step Wanderful CI polish):
  - Debug `build-for-testing` (`iPhone 17 Pro`): **succeeded**.
  - Release simulator build (`generic/platform=iOS Simulator`, `CODE_SIGNING_ALLOWED=NO`): **succeeded**.
  - Unit tests (`OnboardingFirstRouteTests`, `AccountAuthenticationTests`, `ReleaseSurfaceTruthTests`, `TrailThemeAccessibilityTests`, `OnboardingProfileBridgeTests`): **all passed**.
  - Visual QA: inspected simulator screenshots of `--trailbuddy-review-screen onboarding-account` in German Light Mode and Dark Mode (verified layout above the fold, zero truncation, crisp sketched icons, and Apple HIG button contrast).
- Earlier commit (`d01d93f`, 9-page Wanderful CI redesign & swiping):
  - Debug `build-for-testing`, Release simulator build, 6 unit test suites (incl. `CurrentLocationResolutionTests`, `SuperwallOnboardingClientTests`), all 7 onboarding UI tests in `TrailMindCriticalPathUITests`, and visual QA screenshots across all 9 German pages (Light + Page 5 Dark): **all passed**.
- External Superwall dashboard (outside Git): promoted Paywall `302366` ("Wanderful – Route preview (DE/EN)") to live v4 and wired Campaign `107450` (`personal_route_preview`) to it (`100%` variant, audience `size(device.activeEntitlements) == 0`).
- 2026-12-22, iPhone 17 Pro simulator, iOS 26.5:
  - Full `TrailMindTests` with the tracked configuration: 1283 run, 1277 passed, 3 skipped, 3 failed. The same 3 StoreKit tests fail on `origin/main` (`74a2208`): `StoreKitCatalogTests.testCatalogLoadsTestOnlyWeeklyAndAnnualSubscriptions`, both `StoreKitTransactionLifecycleTests`. No new failure.
  - 7 onboarding UI tests in `TrailMindCriticalPathUITests`: passed. Release simulator build: succeeded.
  - Personal lane configuration: `OwnerPhoneTestConfigurationTests` (8) and `AccountAuthenticationTests` (22) passed.
  - Live, with a temporary UI test that was not committed: a real plan led to the Superwall paywall in English and German with App Store sandbox prices and the planned route drawn on it; onboarding reached the account step after a double tap on the location page.
  - Not run: other UI tests, real Sign in with Apple, purchases, dark mode of the paywall.
- 2026-12-23, after the swipe gate fix, same simulator, tracked configuration:
  - All 9 onboarding UI tests in `TrailMindCriticalPathUITests`: passed, two runs in a row. While working on the fix, `testOnboardingSupportsPageToPageSwiping` failed once more after the final code was in place: the recording shows no movement at all, so the first gesture after a cold launch under heavy Mac load probably did not reach the app. It passed in the four runs after that.
  - Full `TrailMindTests`: 1283 run, 1277 passed, 3 skipped, 3 failed (the same 3 StoreKit tests as on `origin/main`). Release simulator build: succeeded.
  - Review finding "Profile card ignores German" checked and not valid: `Text(condition ? "a" : "b")` with literals resolves to a localized text.

External state on 2026-12-22 (outside Git): App Store Connect subscriptions weekly and annual are `READY_TO_SUBMIT` (App Review screenshot of the real paywall uploaded, nothing submitted); Superwall app linked to the App Store app; App ID has the Sign in with Apple capability.

## Remaining and next action

- Owner: create the Sign in with Apple key, approve PR #130 and this PR. Then follow `backend/docs/apple-account-lane.md` to switch the backend lane on.
- Device receipt on the owner's iPhone: sign in, sign out, delete; sandbox purchase, cancel, restore.
- Launch build later: Release entitlement, `scripts/release-contract.json`, artifact verifier, both account flags, submission pack, App Privacy answers and privacy page. `codex/route-weather-live-device` also changes the Release entitlements and contract, so merge that first or reconcile.

## Continuation

Fetch `origin/codex/onboarding-redesign`, inspect the latest commit, and read this handoff before making follow-up edits.
