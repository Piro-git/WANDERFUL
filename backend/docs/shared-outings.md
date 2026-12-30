# Shared outings

Lets signed-in people plan one outing together. Part of the Apple account lane and off unless `SHARED_OUTINGS_ENABLED=true` (and `APPLE_ACCOUNT_ENABLED=true`). While it is off, its paths answer `404`, the app shows no sharing, and outings stay on the phone.

## Requests

All are `POST` with a JSON body. Everything except `preview` needs `Authorization: Bearer <account session>`.

| Path under `/api/account/outings/` | Body | Answer |
| --- | --- | --- |
| `list` | – | every outing of this account |
| `create` | `outing`: id, title, firstDay, dayCount, me | the outing; asking twice creates one |
| `sync` | `id`, `changes`, `routes` | the current state after the changes |
| `route` | `id`, `routeID` | one route, as the app packed it |
| `invitation` | `id`, `action`: `current`, `renew`, `off` | link token or null |
| `preview` | `token` | title, dates, number of people, key figures of the tours |
| `invited` | `token` | the same plus the places kept for guests |
| `join` | `token`, `name`, `look`, `guest` | the outing |
| `leave`, `delete` | `id` | – |

The app compares its outing with the last state it got from the service and sends the difference, so changes made without a connection arrive later. A tour that is new travels with its packed route in `routes`; sending the route of a known tour again replaces it and raises its `routeVersion`, so the other apps fetch it. A change that comes too late or that a person may not make is skipped; the answer always carries the state that counts. Rules live in `src/outings/outingDocument.js`.

## Who may do what

- Everybody in the outing changes title, dates, tours, things and guests.
- People vote and bring things for themselves or for a guest, never for somebody who is signed in.
- Only the owner takes out a signed-in person, renews or ends the link, and deletes the outing. Taking somebody out ends the link.
- When the owner leaves, the longest-standing member takes over. The last one leaving deletes the outing.

## What it stores

- Title, dates, names, Buddy looks, tours, meeting points, votes, things, routes and the invitation token are encrypted (AES-256-GCM) before SQL. The tables hold random IDs, membership, a revision and timestamps.
- The link is `https://getwanderful.app/ausflug#<token>`. The part after `#` never reaches a web server or a link preview. The page asks the service for the preview, which contains no names and no meeting point.
- Links end after 30 days, or when the owner ends them. An outing nobody changed for 400 days is deleted at the next `create`.
- Deleting an account takes the person out of every outing in the same transaction, also while sharing is switched off. Tours they added stay with the group without their name.
- Logs carry path, status and error code only.

Limits: 13 people, 30 tours, 24 things, 40 outings per account, 1.2 million characters per packed route, 12 million per outing, 90 requests a minute per address and instance.

## Switching it on

1. The Apple account lane works in production ([apple-account-lane.md](apple-account-lane.md)).
2. `node backend/scripts/run-account-postgres-tests.js` passes (needs local PostgreSQL 16 or newer).
3. This backend version is live. An older one refuses the account login as soon as it can reach the new tables.
4. The owner approves the database change. Run `backend/sql/shared-outings-v1.sql` once as `postgres`. It refuses to run a second time.
5. Set `SHARED_OUTINGS_ENABLED=true`, redeploy from `main`, and check that `preview` with an invented token answers `410` instead of `404` or `503`.
6. `https://api.getwanderful.app` must answer: the invitation page (`wanderful-landing-trail-buddy/ausflug.html`) asks it for the preview. On 2026-12-30 `/healthz` there still answered `404`.
7. In `privacy.html` and `datenschutz.html`, remove `class="draft"` and the notes from the section about trips with friends, rebuild and publish the site. Update the App Privacy answers.
8. Ship an app build with `WANDERFUL_SHARED_OUTINGS_ENABLED = true` (`Configuration/Shared.xcconfig` and `scripts/release-contract.json`).

Rollback: set `SHARED_OUTINGS_ENABLED=false` and redeploy. The app keeps its copy of every outing.
