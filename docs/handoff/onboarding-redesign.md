# Task handoff: Wanderful CI onboarding redesign

- Task / branch: `codex/onboarding-redesign` (from `origin/main` at `4cabc8b`)
- Status: ready for owner review (branch pushed, not merged)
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
- **Localization (`TrailMind/Localizable.xcstrings`):**
  - Added 27 natural German translations for all new subtitles, profile stamps, companion notes, landscape captions, account buddy note, and passport copy (verified by `OnboardingFirstRouteTests.testPersonaCopyHasGermanTranslations`).
- **Tests:**
  - Extended `OnboardingFirstRouteTests` with German localization coverage for new strings (including the `.account` step buddy note) plus swipe-resolution and consent/pre-alert gate unit tests.
  - Added `TrailMindCriticalPathUITests.testOnboardingSupportsPageToPageSwiping` verifying real forward and backward swiping across onboarding pages.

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
- Not run on latest commit: full unrelated `TrailMindTests` / `TrailMindUITests` suites, re-running XCUITest after `.account` visual polish (no paging or default-step logic changed), and `origin/main` baseline comparison (deferred until merge prep).

## Remaining and next action

- Tracked `Configuration/Shared.xcconfig` intentionally keeps `WANDERFUL_ACCOUNT_ENABLED = false` and `WANDERFUL_APPLE_SIGN_IN_ENABLED = false` until external Apple Developer Portal (`Sign in with Apple` capability on `app.getwanderful.ios`, `.p8` key, Xcode entitlement `com.apple.developer.applesignin`) and backend Postgres/Vercel setup (`012_apple_accounts.sql`, `APPLE_ACCOUNT_*` env vars on the public Postgres runtime rather than `PERSONAL_TEST_ENABLED=true`) are in place; flipping those flags will also require updating `ReleaseSurfaceTruthTests`, `OnboardingFirstRouteTests`, and `scripts/release-contract.json`.
- Owner review of the redesigned onboarding screens, paywall timing preference (1 free route vs. earlier gate), and swipe feel on device.
- Before merging into `main`, run the full pre-merge checklist from `AGENTS.md` (including `origin/main` merge and comparison).

## Continuation

Fetch `origin/codex/onboarding-redesign`, inspect the latest commit, and read this handoff before making follow-up edits.
