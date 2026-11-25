# Task handoff

- Task / branch: in-app privacy and support links / `codex/app-public-links`
- Status: reviewed against `main` at `2ec4f71`
- Goal: point the app's Privacy Policy and Support links to the owner's live
  pages, so production builds and App Store Connect use the same URLs.

## Completed and decisions

- `Configuration/Shared.xcconfig`: `PRODUCTION_PRIVACY_POLICY_URL` =
  `https://getwanderful.app/datenschutz`, `PRODUCTION_SUPPORT_URL` =
  `https://getwanderful.app/support` (escaped as `https:/$()/…`).
- Staging and local values stay empty: the Staging scheme's UI test
  `testNativePrivacyAndHelpRemainReachableWithoutConfiguredWebLinks` expects no
  web links. Terms of use stay empty (Apple's Standard EULA applies unless a
  custom EULA is set in App Store Connect; needed before subscriptions ship).
- The verifier requires the exact approved destination for each production
  link in both the release contract and artifact, with an empty terms URL.
  Regression fixtures cover swapped links, a matching but invalid swapped
  contract, and an empty support link.
- `ReleaseSurfaceTruthTests` compares the approved contract destinations with
  the tracked Xcode settings and checks that the app accepts both URLs.
- The privacy policy is German only for now; an English version is planned.

## Checks

- Both production URLs returned HTTP 200 with their expected page headings.
- Xcode resolved both links in Release and left all three link settings empty
  in Debug and Staging. The built Debug app contains the empty keys in its
  Info.plist.
- Xcode 26.5 / iOS 26.5 Simulator passed all 23 tests in
  `ReleaseSurfaceTruthTests` and `PublicAppLinksTests`.
- Backend syntax check passed. Backend fixtures: 2,446 passed, 18 skipped.
  Route acceptance: 10 passed. Research deployment configuration verified.
- Release artifact verifier: 63 command cases and stale-report recovery passed.
- Landing site check verified all six sitemap pages and their links and assets.
- No Greptile review, inline comment or check was attached to the original head.
- The original GitHub Actions job never started. Its annotation cited account
  billing. The original Vercel preview predated the landing-site root directory
  added to `main`, which is now present on the PR branch.

## Remaining and next action

1. Verify the GitHub and Vercel checks for the updated branch before merging.
2. In App Store Connect, set Privacy Policy URL and Support URL to the same values.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
