# App Attest physical-device verification

Simulator tests use injected fakes only and do not demonstrate real App Attest verification.

The shared public V1 backend must admit TestFlight (2) and App Store (4)
installations. Set `APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES=2,4` for that
origin and verify it with `check-public-lane-config.js --submission` before
release. Category 1 identifies an operating system executable. Keep category 3
for development-signed tests on a separate development service. See
[Apple’s validation categories](https://developer.apple.com/documentation/devicecheck/validating-apps-that-connect-to-your-server).
Check the allowed build numbers separately for each release.

Run these checks after the Apple App ID capability, App ID prefix, production backend URL, allowed validation categories, allowed build versions, and durable repository are configured:

- Development-signed physical device: fresh install, registration, one session, and three concurrent loop variants.
- Relaunch: Keychain key ID is reused; route-session token is not reused across launch.
- Reinstall/key recovery: stale or unavailable key produces a new registration without unrestricted fallback.
- Network interruption during challenge, attestation, assertion, and route calls.
- Device/server clock differences around challenge and two-minute session expiry.
- Background and foreground during session creation and concurrent routing.
- Server-invalidated, expired, and exhausted route sessions refresh once with a new request ID.
- Unsupported-device policy returns the safe user message and never enables unauthenticated production routing.
- TestFlight build validates with the production App Attest environment and configured TestFlight category.
- App Store-signed build validates with the production environment and configured App Store category.
- Release archive inspection confirms there is no GraphHopper key or key-bearing GraphHopper URL.

Record device model, OS version, signing channel, bundle version, backend environment, and pass/fail result without recording key IDs, challenges, assertions, tokens, coordinates, or route bodies.
