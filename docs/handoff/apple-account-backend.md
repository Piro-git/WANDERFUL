# Apple account backend — task handoff

Branch `codex/apple-account-backend`, base `main` at `74a2208` (2026-12-22). Belongs to the owner's decision to bring Sign in with Apple into V1 at the end of onboarding, optional, Apple only. The app part is on `codex/onboarding-redesign`.

## Done

- `/api/account/*` is served by its own lane on Vercel (`backend/src/accounts/vercelAccountRuntime.js`), next to the personal test lane that replaces every other endpoint today. Off by default.
- Client secret signed at runtime (`appleClientSecret.js`) instead of a stored token that expires after six months.
- Deletion now consumes a fresh one-time authorization code and binds it to the same Apple user, then revokes, then deletes. This closes gate 4 of `docs/release/account-store-20260926/README.md` in code; the device receipt is still open.
- Own database login and row level security (`backend/sql/apple-account-runtime-v1.sql`), proven on a disposable local PostgreSQL with a hosted-style operator.
- Internal error codes no longer reach clients; made-up Apple key IDs no longer trigger a request to Apple each time.
- At most 20 account requests a minute per address and instance, answered before any database access (review finding on PR #130).
- The Vercel public lane no longer hands accounts the App Attest pool: that role has no account tables and its admission probe forbids granting them. The standalone server (`serviceLifecycle.js`, not deployed) is unchanged.

Operation and environment: `backend/docs/apple-account-lane.md`.

## Live state, 2026-12-22

- Database (`wanderful` production project): `apple-account-runtime-v1.sql` applied, login password set. Read-only check with the production code path: verified TLS, role and grants exact, both tables empty. Migration 012 is not entered in the ledger (011 is still missing there and the ledger is a strict prefix check).
- Vercel production: database URL, three random keys, client IDs and team ID are set. `APPLE_ACCOUNT_ENABLED` is unchanged. Missing: `APPLE_ACCOUNT_KEY_ID`, `APPLE_ACCOUNT_PRIVATE_KEY`.
- App ID `app.getwanderful.ios`: Sign in with Apple capability enabled.

## Checks

Run on this branch and on `main` (`74a2208`), Node 22.22.3:

| Check | `main` | branch |
| --- | --- | --- |
| `npm run build` | pass | pass |
| `npm test` | 2607 tests, 1 fail, 18 skipped | 2621 tests, the same 1 fail, 19 skipped |
| `routeAcceptance.test.js` | pass | pass |
| `configure-research-app.js --check` | pass | pass |
| `scripts/run-account-postgres-tests.js` | – | pass (PostgreSQL 17, the additional skip above) |

The one failure on both is `stagingPhase1V2DiffCheckEvidence` ("requires every committed correction after the sealed checkpoint to be clean").

GitGuardian marks PR #130 red for the made-up database URL in `backend/test/vercelAccountRuntime.test.js` (password `synthetic`). It is a test value, not a credential.

## Next

1. Owner creates the "Sign in with Apple" key in the developer portal; store key ID and `.p8` as environment values.
2. Merge, set `APPLE_ACCOUNT_ENABLED=true`, redeploy from `main`, confirm READY, `/healthz` and `400` for an empty sign-in request.
3. Device receipt: sign in, sign out, delete with a fresh Apple confirmation, and check that Apple no longer lists the app under the Apple ID.
