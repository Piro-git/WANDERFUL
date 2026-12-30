# Apple account lane

Serves `POST /api/account/apple/sign-in`, `/api/account/sign-out` and `/api/account/delete` on Vercel, next to whichever planning lane is active (personal test or public). It is off unless `APPLE_ACCOUNT_ENABLED=true`; any missing or invalid setting closes only these paths with `503 account_unavailable`, never planning.

## What it stores

`trailmind_app.apple_accounts` holds a random account ID, a keyed hash of Apple's user ID, and Apple's refresh token (AES-256-GCM). The app requests neither name nor email. The service discards unsolicited contact claims and never writes the legacy email column. `apple_account_sessions` holds a keyed hash of each session token, valid for 30 days. **Trail profile, routes and packing lists are not stored in the account**; there is no sync. The one exception is an outing that somebody shares on purpose, see [shared-outings.md](shared-outings.md); it is off by default.

## Security properties

- Sign-in and deletion both need an Apple-signed ID token with the app's nonce **and** a fresh one-time authorization code, exchanged server-side and bound to the same Apple user.
- Deletion revokes Apple's tokens first and deletes afterwards. If revocation fails, nothing is deleted and the app can retry.
- The client secret is signed at runtime from the developer key and lives ten minutes. There is no stored secret that expires after six months.
- The lane has its own login `wanderful_account_runtime`, which can reach only the two account tables and, once created, the three tables of shared outings. The runtime checks this before the first request and refuses a wider role. App Attest's role deliberately gets no access; its admission probe rejects foreign grants.
- Each address gets 20 account requests a minute per instance, then `429 too_many_requests` before any database access. The address stays in memory for that minute and is never logged.

## Environment

| Name | Value |
| --- | --- |
| `APPLE_ACCOUNT_ENABLED` | `true` to serve the lane |
| `APPLE_ACCOUNT_CLIENT_IDS`, `APPLE_ACCOUNT_CLIENT_ID` | the app's bundle ID, `app.getwanderful.ios` |
| `APPLE_ACCOUNT_TEAM_ID` | Apple team ID |
| `APPLE_ACCOUNT_KEY_ID`, `APPLE_ACCOUNT_PRIVATE_KEY` | "Sign in with Apple" key from the developer portal (`.p8` text, sensitive) |
| `APPLE_ACCOUNT_ENCRYPTION_KEY`, `APPLE_ACCOUNT_SUBJECT_HASH_KEY`, `APPLE_ACCOUNT_SESSION_HASH_KEY` | independent random 32-byte base64url values (sensitive). Losing or changing the first two makes existing accounts unreadable. |
| `APPLE_ACCOUNT_DATABASE_URL` | session pooler URL of `wanderful_account_runtime`, port 5432, `sslmode=verify-full&sslrootcert=/tmp/wanderful-app-attest-ca.pem` (sensitive) |
| `APP_ATTEST_DATABASE_CA_PEM`, `APP_ATTEST_DATABASE_CA_SHA256` | already set; shared database CA |

## Production handoff

The [December 22 record](../../docs/handoff/apple-account-backend.md) reports
that the production tables, database role and password already exist. **Do not
repeat the database bootstrap.** The Apple signing key and key ID were still
outstanding. Set them directly in the protected service environment. Never
commit or log them. Test the enabled service only after an authorized rollout
from `main` and confirmation of the correct deployment.

For an offline check of an operator-supplied configuration, run
`node backend/scripts/check-public-lane-config.js --submission /path/to/private.env`
from the repository root. Keep the file outside the repository. This checks
both services with the release identity and emits only check names and results.
It cannot validate Apple's grant, database privileges or network reachability.

## Bootstrap for a new environment only

1. `node backend/scripts/run-account-postgres-tests.js` (needs local PostgreSQL 16 or newer).
2. Run `backend/sql/apple-account-runtime-v1.sql` once as `postgres`. It refuses to run a second time. It matches `migrations/012_apple_accounts.sql`, which stays outside the live migration ledger.
3. Set the login's password with a locally computed SCRAM verifier, so the plain password never passes through a SQL tool.
4. Set the environment values, deploy, then check that an empty sign-in request answers `400 invalid_request` (lane open) and not `404` (off) or `503` (misconfigured).

Rollback: set `APPLE_ACCOUNT_ENABLED=false` and redeploy.

## Open

Apple's server-to-server notifications (a person removes the app under their Apple ID settings, or deletes their Apple ID) are not received yet. The app checks the credential state itself when the account screen opens.
