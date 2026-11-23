# Task handoff

- Task / branch: in-app privacy and support links / `codex/app-public-links`
- Status: ready for review
- Last writer: local; handed off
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
- `scripts/release-contract.json` pins the two URLs; the verifier's contract
  check accepts only empty values or `https://getwanderful.app/<page>`, and
  requires the terms URL to stay empty.
- `ReleaseSurfaceTruthTests` asserts the reviewed production values and that
  `WanderfulPublicLinks` accepts both URLs.
- The privacy policy is German only for now; an English version is planned.

## Checks

- `xcodebuild -showBuildSettings`: Release resolves both URLs; Debug and
  Staging leave them empty.
- `zsh scripts/test-release-artifact-verifier.sh`: passed (60 cases).
- `xcrun swiftc -parse` on the changed test file: passed.
- `node --test` on `releasePackage`, `outdoorResearchMigration`,
  `dormantSupabasePlanningIsolation`: 30/30 passed.
- Not run: the Xcode unit and UI test suites (about 4 GB free disk on the Mac
  at the time; a simulator build risks filling it).

## Remaining and next action

1. Run `ReleaseSurfaceTruthTests` and `PublicAppLinksTests` in Xcode, then merge.
2. In App Store Connect, set Privacy Policy URL and Support URL to the same values.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
