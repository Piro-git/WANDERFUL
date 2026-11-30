# Task handoff

- Task / branch: in-app privacy and support links / `codex/app-public-links`
- Status: reviewed and verified locally against `main` at `a9b9c60`; ready to merge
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

## Review before merge (2026-11-28)

GitHub Actions cannot run on this private repository right now (account billing),
so the red PR check never executed. All checks were run locally instead:

- Merged current `main` (`a9b9c60`) into the branch without conflicts. Main's
  new commits touch only the landing site and the backend engine bench.
- Both URLs return HTTP 200 without redirects (`Datenschutz · Wanderful`,
  `Support · Wanderful`).
- Release simulator build: the Info.plist holds both production URLs, an empty
  terms URL, and Monetization and Superwall stay `false`. Debug and Staging resolve
  the `LOCAL_`/`STAGING_` values, which stay empty.
- Built-artifact verifier on the unsigned Release simulator app: 40 passed, 5 failed,
  the same as `main`. The four signature checks fail because the build is unsigned.
  `release_composition_markers` also fails on `main`: the Release binary contains
  `--trailmind-ui-testing` from production views (separate follow-up, not caused here;
  fixed later by PR #66).
- Full `TrailMindTests` (Xcode 26.5, iPhone 17 Pro, iOS 26.5): 8 failures on both
  `main` and this branch, the same 8 cases (3 StoreKit runtime, 4 research-planning
  expectations, 1 condition-card render, all addressed or documented in PR #45).
  A ninth, timing-based photo test failed once under parallel clones. It passed
  in a serial rerun together with `ReleaseSurfaceTruthTests` and `PublicAppLinksTests`
  (50/50).
- Backend: 2,446 passed, 18 skipped, 0 failed. Route acceptance 10/10. Research
  deployment configuration check passed. Verifier self-tests: 63 cases plus stale-report recovery passed.
- `backend/src/operations/releasePackage.js` still expects archived Apple audit
  packages to record empty tracked links. That validates dated evidence packages,
  not this configuration, so a future release package must record the new values.

## Remaining and next action

1. In App Store Connect, set Privacy Policy URL and Support URL to the same values.
2. Before a future dated Apple release package, update its public-link audit
   expectations to the approved URLs.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
