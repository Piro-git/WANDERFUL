# Task handoff

- Task / branch: planning composer redesign · `codex/planning-composer-redesign` (from `origin/main` at PR #16 merge)
- Status: ready for review (draft PR)
- Last writer: local Mac; active
- Goal: make "Describe your route" fast and calm in the Wanderful valley style, and ask for online planning permission once instead of on every request.

## Completed and decisions

Approved by the owner in chat via an HTML mockup (composer with keyboard, open privacy disclosure, onboarding step, first-request fallback).

- **Composer** (`PromptComposerView`): valley-green sheet (large detent) with Trail Buddy and a speech bubble, a cream request card containing the text editor, wish chips (views, water, forest, quiet, food stop; they append a short phrase in the app language and disappear once used) and a sun-yellow mic button. Voice states (preparing, listening, denied, failed, stopping) appear as a panel below the card. The speech language is a toolbar menu (top left), Close is an `xmark` (top right). The build button is a `safeAreaInset`, so it sits right above the keyboard; no scrolling to submit.
- **Permission once:** `OnlinePlanningConsent` stores an accepted version in `UserDefaults` (`wanderful.onlinePlanningConsentVersion`). Bump `currentVersion` when the named recipients change so everyone is asked again.
  - Not granted: a cream card ("One quick yes first") names Google Gemini, research services and GraphHopper, with "How it works" unfolding the details and privacy link. The button reads "Allow & build route"; tapping it is the explicit permission and submits.
  - Granted: one line "Online planning is on" that unfolds the three steps, privacy policy and "Turn off".
  - The example-place sheet uses the same card/status and button.
- **Onboarding:** new step `online-planning` between trust and the profile recap: three service cards, what is shared, privacy link, primary "Allow online planning", secondary "Not now". "Skip personalization" still skips everything; the composer then asks on the first request.
- **Profile:** "Online planning" toggle under Language with a footer naming the recipients.
- **UI tests:** every UI-test launch clears the stored permission (`--trailmind-ui-online-planning-allowed` opts in), so tests stay deterministic.
- German/English copy lives in `OnlinePlanningConsentCopy`; onboarding page titles stay English like the rest of onboarding, except this step's title/body which follow the app language.

## Checks

- `xcodebuild build` and `build-for-testing` (iPhone 17 Pro simulator): succeeded.
- Unit: `OnlinePlanningConsentTests` (new, 4), `ReleaseSurfaceTruthTests` (onboarding is now 9 steps), `PrivacyReleaseContentTests`, `OnboardingProfileBridgeTests`: 45/45 passed.
- Full `TrailMindCriticalPathUITests`: 30 passed, 11 failed. All composer, consent and onboarding tests pass (including the new `testOnlinePermissionIsAskedOnceAndCanBeTurnedOff`). The 11 failures are outside this change and were not fixed: 5 research-scenario tests stop with "AI route understanding is unavailable" from the planner guard added on main in 2f4dd75 (2026-11-04), because the UI-test parser is rule-based; 6 App Store visual QA / premium tests fail when opening a route detail from suggestions or Saved. A main baseline run was not possible (disk nearly full), so "pre-existing" is inferred from the code, not measured.
- A simulator build must not include the ignored `Configuration/PersonalTest.xcconfig`: it enables live research planning and makes UI-test planning fail with "AI route understanding is unavailable".

## Remaining and next action

Owner review on device. Not validated: VoiceOver spoken output, real device keyboard behaviour, German onboarding copy on device. Possible follow-up: unify `composerSticker` with the route detail branch's sticker helper once both are merged.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.

## Consent review

The Profile toggle opens the same disclosure used for renewed permission mid-plan. The consent version is written only after confirmation. Initial planning, clarification and retry check the permission in the planner, and revocation cancels ongoing planning work. A pending answer or retry resumes after explicit permission. The current disclosure version must match the saved version.

The App Review notes, privacy policy, support page and privacy controls describe the same permission. The focused iOS checks cover the disclosure version, app relaunch, revocation during an unfinished plan and resumed retry and clarification.

After a recording ends, the speech-language menu is available and Undo recording remains a separate action. The first focused run passed 42 simulator tests, followed by the updated clarification test. The public-site validator and eight template tests passed.
