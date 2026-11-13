# Launch privacy and provider review — 2026-11-13

Status: **not launch-ready; source review and preparation, not production or legal verification.** Base: `origin/main` at `5a526e3`. This review supersedes conflicting historical descriptions only for the points below. The submitted build and deployed services must be checked again before publication.

## Proposed V1 decision

Recommend V1 without user accounts, Apple sign-in, cloud profile sync, payments, subscriptions or Superwall presentation. **Owner confirmation is pending.** `Configuration/Shared.xcconfig` defaults `WANDERFUL_ACCOUNT_ENABLED`, `WANDERFUL_APPLE_SIGN_IN_ENABLED`, `SUPABASE_ONBOARDING_SYNC_ENABLED`, `MONETIZATION_ENABLED` and `SUPERWALL_ENABLED` to false. This is source configuration, not evidence of the signed build or backend environment. Freeze and inspect both before release. Do not describe the product as free forever.

Account creation triggers Apple's in-app account deletion requirement. The repository contains an account delete endpoint and client, but their existence does not prove the complete deployed flow, Apple token revocation, cloud-data deletion, retries and failure handling. If accounts are enabled, make end-to-end deletion work and verify it on the final environment and device, including associated data and the privacy documentation, before release. [Apple guidance](https://developer.apple.com/support/offering-account-deletion-in-your-app/).

## Data flows and disclosure work

The static site is a **draft**, with required unknown owner inputs and a validator that rejects the checked-in placeholder. It is not proof of a public site. The existing templates describe online planning, optional speech, local data, route guidance and Wikimedia photos. They must be reconciled with the exact signed build and deployment; in particular the template describes Gemini and research when enabled, whereas tracked production research configuration defaults to off and may be overridden. Do not publish that conditional template as a verified inventory. Check direct Wikimedia requests, coordinates and image metadata against the final app behavior; identify every active search, geocoding, AI, routing, hosting and other recipient, including server-side subprocessors. Confirm their actual roles, regions, terms and retention. Do not assume all recipients are processors or that unverified contracts exist.

- Planning may send request text, place/route coordinates, preferences and security data to backend and enabled providers. Verify actual payloads, network destinations, log fields, caches, backups, retention and deletion for success and failure. App Attest may link security records to an installation.
- Local profile and saved routes, optional Apple Speech, location/guidance, GPX exports and optional image requests require final-build verification. Local deletion does not automatically delete external records.
- Security and hosting metadata, IP addresses and support email need actual handling and retention decisions. Verify whether and how requests can be located or deleted without an account.
- App Privacy answers must include third-party practices and distinguish on-device-only data from data collected under Apple's definition. The existing engine-enabled worksheet is provisional: reconcile prompt/content, precise or coarse location, identifiers, diagnostics and SDK declarations against provider retention and the signed archive's privacy report. Do not assume “Data Not Collected”, unlinked data, or no tracking without evidence. [Apple definitions](https://developer.apple.com/app-store/app-privacy-details/).
- Complete the public-site owner inputs outside Git: legal operator and address, monitored privacy/support contacts, domain, site host and access logs, legal bases, rights contact/authority, provider specifics and transfer safeguards, storage/retention and children policy. Have the operator and qualified legal reviewer approve the resulting text. Use the existing validator and release render procedure; verify public HTTPS pages and configure the app and App Store URLs only after publishing.

## GraphHopper production gate

**Actual production package and agreement: unknown.** No account, invoice, subscription, contract or provider confirmation was inspected. GraphHopper's [terms §5](https://www.graphhopper.com/terms/) permit commercial use of Free during development; production commercial use is subject to inquiry. Obtain written confirmation covering this app and production use, or select an appropriate paid package. The [pricing page](https://www.graphhopper.com/pricing/) identifies commercial packages; actual price, credits, selected options and contract terms must be checked at purchase time. Do not subscribe or change billing without the owner.

Ask GraphHopper to confirm whether this backend's use constitutes redistribution under §5.2, the permitted caching, attribution (including map-data attribution), expected usage/credit capacity, data processing and retention, and whether any special agreement is required. Do not assume that a paid package automatically settles those questions. Record the answer and effective contract in the owner's private release evidence, without credentials or contract contents in Git.

## Acceptance before public release

1. Owner confirms the V1 scope and identifies the actual provider account/tier and written rights for production.
2. Capture the exact signed app configuration, SDK privacy report and deployed provider/data-flow/retention evidence; reconcile the privacy worksheet and public text. Review privacy, consent and support paths on the device.
3. Complete and approve owner inputs, publish and verify the privacy and support URLs, and enter the corresponding App Store Connect privacy answers. These are outstanding external actions; this document makes no claim they occurred.
4. Re-review if accounts, payment, provider configuration, data flows or the final build change. App Review and legal compliance cannot be inferred from this source review alone.
