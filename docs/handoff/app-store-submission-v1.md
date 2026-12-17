# Task handoff

- Task / branch: App Store submission pack for V1 / `codex/app-store-submission-v1`
- Status: ready for review (draft PR, docs only)
- Last writer: local Mac agent; handed off for owner review
- Goal: one current, ready-to-paste App Store submission pack for V1 (EN and DE),
  replacing the July–November drafts.

## Completed and decisions

- New `docs/release/APP_STORE_SUBMISSION_V1.md`: listing text EN/DE with counted
  limits, URLs, category, App Privacy answers per Apple data type with file
  references, age rating (4+ vs 16+ laid out, 16+ recommended, owner decision),
  App Review notes (3,590 / 4,000 characters), export compliance, screenshot plan,
  open questions and an ordered App Store Connect checklist.
- One-line "Superseded by" note added at the top of
  `APP_STORE_METADATA_AND_TRACEABILITY.md`, `STORE_COPY_2026-09-15.md`,
  `APP_PRIVACY_DRAFT.md`, `APP_REVIEW_NOTES.md`, `SCREENSHOT_PLAN.md`,
  `PRIVACY_MANIFEST_DECISION.md` and `app-store-v1/STORE_LISTING_V1_2026-11.md`.
  Nothing deleted.
- Fixed prices left out of the store description (German text also serves CHF
  storefronts); the November draft had them. Owner to confirm.
- No personal name or email in the pack: `<owner contact>` and `<copyright holder>`
  placeholders.
- Verified in code: no accounts in Release, Restore/Manage in Profile, Apple Speech
  without forced on-device recognition, When-In-Use + `location` background mode,
  no IDFA/ATT, SuperwallKit 4.16.1 sends IDFV and an AdServices token, backend
  `provider_call_usage` holds counts only, `ITSAppUsesNonExemptEncryption` not set.

## Findings for the owner (details in the pack, section 8)

- Release config on `main` still has Superwall, research and the backend URL off or
  empty; a Release build cannot plan or show the paywall yet.
- Live privacy policy says Gemini free tier; affects App Privacy purposes and
  possibly the age rating (Gemini terms age clause; verify).
- Profile shows "Account sign-in is not available in this build." — may look
  unfinished to App Review; suggest hiding the section (code change).
- Privacy manifest declares only DeviceID; suggest adding Precise Location and Other
  User Content (code change plus release contract).

## Checks

- Markdown sanity read of the new file: tables have consistent columns, code fences
  balanced, character counts re-run by script after the last edit.
- `git diff --stat` reviewed.
- Not run, by instruction: no Xcode build, simulator, tests or screenshots (another
  agent was running UI tests; disk under 3 GB). No App Store Connect, Superwall,
  Vercel or Supabase access. Live website URLs not checked.

## Remaining and next action

Owner reviews the pack and answers the open questions. Then: the small code changes
(hide Account section, privacy manifest, `ITSAppUsesNonExemptEncryption`), the
Release configuration, and the App Store Connect checklist in order.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.

## Apple account setup — 2026-12-16 / 2026-12-17

- Done in App Store Connect by the owner: app record (`app.getwanderful.ios`, SKU
  `WANDERFUL-IOS-001`), temporary Admin key revoked, Paid Apps Agreement Active,
  bank account Active, U.S. Certificate of Foreign Status and W-8BEN Active.
  EU Digital Services Act trader status submitted with the Gewerbeanmeldung:
  In Review as of 2026-12-17.
- Done through the API with the App Manager key `Wanderful Subscriptions`
  (key file stays on the owner's Mac): subscription group and both products, see
  `docs/release/APP_STORE_SUBMISSION_V1.md` → Subscription fields. Prices: USD base,
  Apple equalization everywhere (owner chose EUR 44.99 / 6.99 over 39.99 / 5.99).
  Verified by a separate read.
- Superwall (2026-12-17, at the owner's request, through the local CLI session):
  app 52425 bundle ID changed from `com.trailmind.app` to `app.getwanderful.ios`
  (no SDK devices reported), API key `6DG8XQAZ2Q` saved and accepted by Apple, and
  Apple's production and sandbox server notification URLs set to this app's Superwall
  URL (verified `already_set` / `this_app`). Revenue provider left unset.
- Open: review screenshots (TestFlight), Small Business Program enrollment (owner),
  Superwall In-App Purchase key (`purchase_key`) not yet saved.
