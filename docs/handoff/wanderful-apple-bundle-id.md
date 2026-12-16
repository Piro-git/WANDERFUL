# Wanderful production App ID

Locally verified on `codex/wanderful-apple-bundle-id` from `7a0a10c`.

## Decisions and evidence

- The owner confirmed individual Apple Developer membership. Apple rejected
  `com.trailmind.app` as unavailable. With owner approval, registered
  `app.getwanderful.ios` as Wanderful via the App Store Connect API on 2026-12-16.
  A second lookup confirmed one universal identifier, In-App Purchase and zero
  matching app records. The owner then confirmed both WeatherKit settings.
- Production uses this ID in Xcode, the runtime identity check, the release
  contract and the backend App Attest example. Local and staging identifiers,
  subscription product IDs and Keychain services remain unchanged. Preserve
  historical receipts and the audit pinned to `21f8450`.
- No key material or team identifiers belong in the repository. The owner should
  revoke the temporary setup key. No agreement, profile, app upload, product,
  Superwall campaign, live environment setting or database was changed here.

## Checks

Both revisions used Node 22, `npm ci --ignore-scripts`, `npm run build` and
`npm test -- --test-concurrency=2`. Builds passed. Each suite had 2,588 passes,
18 skips and one existing committed-range whitespace failure in three website
evidence files from `7a0a10c`. Nine additional failures on the first baseline
run cleared at the lower concurrency. All ten route checks and the research
configuration checks passed on both. The store drafts passed offline checks.

- Debug and Release simulator builds passed on both revisions with Xcode 26.5.
  On iOS 26.5, 1,270 unit tests passed on main and 1,271 on the branch. All
  1,276 shared outcomes matched. The new production rejection test passed.
  The same three StoreKit simulator cases failed on both (catalog, revocation
  and expiration). Of three skipped tests, the offline HTTP case passed
  separately on both with two mock requests each. Two live evaluations remain
  skipped. See [Apple's simulator issue](https://developer.apple.com/forums/thread/826971).
- Both bilingual Release UI tests passed on the first branch run. On main,
  English onboarding timed out on first launch. Both passed on a warm rerun.
- Release verifier self-tests passed on main (81) and branch (82) plus stale
  report recovery. Both simulator products passed 43/47 checks. Flags, service
  configuration, monetization and compiled production host still block release.
  The new built plist, simulator signature and launch log show `app.getwanderful.ios`.
  Both store-copy tests passed and all 33 draft fields validated.
- The branch diff passed `git diff --check`. The two automatic deployments
  were READY on the base commit before merge. Check the merge revision after
  deployment and verify backend health.

## Remaining

Fetch the branch and read the [submission pack](../release/APP_STORE_SUBMISSION_V1.md).
Select the paid signing team and verify App Attest and WeatherKit on a signed
iPhone. Confirm the store name, primary language, SKU and territories before
creating the store record. Keep the public backend, weather and paywall gated
pending their respective checks. No distribution archive or TestFlight proof yet.
