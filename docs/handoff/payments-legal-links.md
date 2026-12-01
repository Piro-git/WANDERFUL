# Task handoff

- Task / branch: owner payment/legal decisions 2026-11-30 / `codex/payments-legal-links`
- Status: ready for review (draft PR; iOS checks below)
- Last writer: local; active
- Goal: Terms of Use = Apple's Standard EULA, privacy link by interface language,
  privacy policy names `free_route_used`.

## Completed and decisions

- Terms of Use: `PRODUCTION_TERMS_OF_USE_URL` (`Configuration/Shared.xcconfig`) is
  Apple's Standard EULA. `scripts/release-contract.json` and the hardcoded contract
  copy in `scripts/verify-release-artifact.sh` require it. The Profile "Terms of
  Use" row was hidden only because the URL was empty, so it now shows in Release
  without a code change; its detail reads "Read Apple's standard license agreement
  (EULA)." (DE: "Lies die Standard-Lizenzvereinbarung (EULA) von Apple.").
- Privacy link by language: a second configured key,
  `WANDERFUL_PRIVACY_POLICY_EN_URL` (`PRODUCTION_PRIVACY_POLICY_EN_URL` =
  `https://getwanderful.app/privacy`), validated by the same strict parser.
  `WANDERFUL_PRIVACY_POLICY_URL` stays the German, authoritative page.
  `WanderfulPublicLinks.privacyPolicyURL(for: AppLanguage)` picks the page for the
  interface language and falls back to the other one if only one is configured.
  Wired in Profile (Privacy & data, online-planning sheet), planning consent card
  and status row, onboarding online-planning step, and the native paywall
  (`PremiumPaywallView`, via the environment locale; falls back to the premium
  configuration's URL). Chosen over deriving the English URL from the German one
  so both values stay explicit in the release contract.
- Privacy policy (`wanderful-landing-trail-buddy/datenschutz.html`, `privacy.html`,
  regenerated `site/`): Superwall also receives whether the free first route was
  already used.
- Docs: `LAUNCH_V1_SCOPE_2026-11.md` (shared gates + "Owner decisions 2026-11-30"),
  `app-store-v1/STORE_LISTING_V1_2026-11.md` notes.
- Not changed on purpose: `docs/release/app-store-v1/SOURCE_EVIDENCE_MANIFEST_V1.json`
  and `APPLE_RELEASE_READINESS_AUDIT_V1.json` are the dated 2026-08-28 package for
  source baseline `21f8450`; their "empty" public-link values are true for that
  baseline and are enforced by `backend/src/operations/releasePackage.js`
  (`false_green_apple_public_links`). Updating them needs a new dated audit, not an
  edit.
- The Superwall-hosted paywall shows its own links; set Terms (EULA) and Privacy
  there in the Superwall dashboard (Guideline 3.1.2). Not done here.

## Checks

See the PR description for the commands, counts and any unrun iOS checks.

## Remaining and next action

Owner review of the draft PR; before merge follow AGENTS.md "Test locally before
every merge". Merging publishes the privacy wording on getwanderful.app.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
