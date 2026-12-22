# Apple account backend — task handoff

Branch `codex/apple-account-backend`, base `main` at `74a2208` (2026-12-22). Belongs to the owner's decision to bring Sign in with Apple into V1 at the end of onboarding, optional, Apple only. The app part is on `codex/onboarding-redesign`.

## Done

- `/api/account/*` is served by its own lane on Vercel (`backend/src/accounts/vercelAccountRuntime.js`), next to the personal test lane that replaces every other endpoint today. Off by default.
- Client secret signed at runtime (`appleClientSecret.js`) instead of a stored token that expires after six months.
- Deletion now consumes a fresh one-time authorization code and binds it to the same Apple user, then revokes, then deletes. This closes gate 4 of `docs/release/account-store-20260926/README.md` in code; the device receipt is still open.
- Own database login and row level security (`backend/sql/apple-account-runtime-v1.sql`), proven on a disposable local PostgreSQL with a hosted-style operator.
- Internal error codes no longer reach clients; made-up Apple key IDs no longer trigger a request to Apple each time.
- The Vercel public lane no longer hands accounts the App Attest pool: that role has no account tables and its admission probe forbids granting them. The standalone server (`serviceLifecycle.js`, not deployed) is unchanged.

Operation and environment: `backend/docs/apple-account-lane.md`.
