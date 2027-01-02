# Wanderful data flow, retention and deletion (V1)

Status: 2 January 2027, for the App Store build on the launch branch, with the chat
with Buddy read at `codex/buddy-chat` 521af70. That branch is not merged yet and still
changes. Read the chat rows again once it is.
This replaces the closed-beta version of 17 July 2026, which is in Git history.

This document says what the code does, what the providers say they keep, and how
data is deleted. It is a careful draft, not a contract and not legal advice.
The public text is the [privacy policy](https://getwanderful.app/datenschutz).
The App Store answers are in [section 3 of the submission guide](APP_STORE_SUBMISSION_V1.md#3-app-privacy-nutrition-label).
All three must say the same thing. Change them together.

**How sure is it?** "Code" means read in the source. "Provider" means the
provider's public statement, read on 2 January 2027. "Open" means nobody has
confirmed it. No network traffic of a release build has been recorded yet.

## Assumed V1 settings

- On: online planning and the chat with Buddy (both Google Gemini), route weather, Superwall, optional
  Sign in with Apple, route guidance, voice input.
- Off: shared trips, Supabase profile sync, Superwall event
  tracking, Google Search grounding (`TRAILMIND_RELEASE_STAGE=public`).
- Hiking paths come from openrouteservice by HeiGIT (Heidelberg). Runs, rides,
  stroller and wheelchair routes move there too, or are hidden at launch (owner
  decision, 2 January 2027). In the code today GraphHopper is still the default: it
  calculates all paths other than hikes and looks up place names. It stays configured
  until that is replaced. Both privacy pages hold a swap sentence for each step.
- The paid Gemini tier is active. Google's terms require it for an app offered in
  the EEA, Switzerland or the UK.

## 1. What leaves the phone

Online planning, route changes, packing tips, report checks and photo lookups need
the online planning permission (`OnlinePlanningConsent.swift`). It can be turned off
under Profile → Online planning.

| Action | Data | First recipient | Passed on to |
|---|---|---|---|
| Plan a route by text or voice | Request text, start and destination with exact coordinates, activity, length, planned start time, Trail Profile preferences | Wanderful backend | Google Gemini, routing service, GraphHopper place lookup, Geoapify, Overpass, Wikidata, Wikimedia Commons, official notice pages |
| "From here" | Exact device location, once | Apple (place name) and the backend, as the start | Like every start: also Google Gemini, routing and place services |
| Suggested starting points | Area and suggested start | Apple (place search, walking directions) | — |
| Place name typed in the app | Name, map area | Apple | — |
| Overnight places on longer tours | Nothing extra from the phone | — | Overpass gets route sections rounded to about 100 m. Place services get the area around a point on the route. |
| Drag a route, move a stop or a day end | Route path, stops with names and coordinates, the change | Backend | Routing service; place services near the route |
| Change a route in words | The same plus the sentence (up to 300 characters) | Backend | Also Google Gemini: sentence, stop names, names of day ends. No coordinates. |
| Talk a tour over with Buddy | The conversation (up to 60 lines), the agreed plan with a rough centre of the region, today's date, language. Once there are tours: length, climb, duration, day lengths, names of day ends and stops. In a trip: its title, area, days, date and number of people, not the names. No device location, no route path. | Backend | Google Gemini: the last 18 lines, the plan without the centre, the tour details, names of sights from the server's own list. No map, place or photo service is asked. |
| Ask Buddy to change a tour | As "Change a route in words". The sentence is the one Gemini wrote from the conversation. | Backend | As above |
| Plan from the conversation | As "Plan a route by text". The request text is made from the agreed plan. | Backend | As above |
| Packing tips | Trip style, distance, duration | Backend | Google Gemini |
| Check local reports | Route path, planned start time | Backend | DWD, Harz National Park, its ArcGIS map service, City of Innsbruck, only where they cover the area |
| Route weather | Start, halfway point and finish, time window, daylight at the start | Apple Weather | — |
| Place photos | Place ID, filename or route points rounded to about 100 m; IP address | Wikimedia, directly from the phone | — |
| Maps, time zone | Map area, start point | Apple | — |
| Voice | Audio | Apple Speech, possibly on Apple servers | The text goes on only when the person sends it |
| App start and paywall | Random user ID and alias, IDFV, IP address, device model, iOS version, language, region, install date, paywall view counts, subscription status; for an offer also activity, route type, distance, climb, duration, outline without coordinates | Superwall (Nest 22, Inc.) | — |
| Purchase | Payment and subscription | Apple | Superwall learns the subscription status |
| Sign in with Apple (optional) | Authorization code, identity token, nonce. No name, no email. | Apple and the backend | — |
| Every protected backend call | App Attest key ID and proof, IP address | Backend, Apple App Attest | — |
| GPX export | The route file | The person or app chosen in the share sheet | — |

**Stays on the phone:** route guidance positions, saved routes, trips, packing
lists, conversations with Buddy apart from what each message sends, the Buddy's look, and the Trail Profile apart from the preferences sent
with a request.

**What Gemini gets in detail** (code, `planner.js`): request text, planned time,
preferences, constraints, the interpreted request, place records with coordinates,
and `verifiedStart` and `verifiedEnd` with exact coordinates. The server adds no
IP address, account or installation ID.

**What the chat does in detail** (code, `backend/src/planTalk/`). One message makes one
call to Gemini, up to four when the region is new or changes. Every call sets
`store: false`. Limits: 600 characters per message, 40 answers in ten minutes per
installation (counted on each server instance), 45 seconds per answer. Every message takes 3 units from the daily budget
shared by all users (540). Voice works as everywhere in the app: Apple Speech makes
text, and only the text that the person sends leaves the phone. The server log has one
line per answer: request ID, number of lines, kind of result, status, duration. A second
line counts tokens. Nothing that was said is logged.

## 2. What the server stores

| Data | Where | Kept for | Linked to a person? |
|---|---|---|---|
| Requests, route paths, sentences, conversations with Buddy | Not written to the database or logs (code) | The request only | — |
| Operational events: request ID, status, duration, counts, categories | Vercel logs | Vercel plan setting. **Open** | No |
| Connection data at the host, including IP address | Vercel | Vercel contract. **Open** | IP address |
| App Attest installation: hashed IDs, public key, receipt, counter, versions, timestamps | Supabase, Frankfurt | 12 months after the last use, deleted nightly | To an installation, not to a name |
| Challenges, route sessions, leases | Supabase | Until expiry plus up to 10 minutes, then the nightly run | To an installation |
| Hash of the connection address for rate limits | Supabase | Until the counting window resets, then the nightly run | Pseudonymous |
| Account: random ID, hashed Apple ID, encrypted Apple token, timestamps | Supabase | Until the account is deleted | Yes |
| Account sessions: token hash, timestamps | Supabase | Valid for 30 days. Expired and signed-out rows go at the next sign-in or with the account. | Yes |
| Database backups | Supabase | Supabase plan setting. **Open** | As above |

Nightly deletion: [App Attest retention](../handoff/app-attest-retention.md).

## 3. What providers say they keep

| Provider | Statement | Source |
|---|---|---|
| Google Gemini, paid tier | Prompts, context and responses 55 days to detect abuse, possibly outside the EU. Not used to improve products. | [Terms](https://ai.google.dev/gemini-api/terms), [abuse monitoring](https://ai.google.dev/gemini-api/docs/usage-policies) |
| Google Gemini, stored interactions | Calls without `store: false` are also kept in the owner's project: 55 days on the paid tier, 1 day on the free tier | [Interactions API](https://ai.google.dev/gemini-api/docs/interactions) |
| GraphHopper | Full request and IP address of the caller (our server) for at most five weeks, servers in Germany | [Privacy policy](https://www.graphhopper.com/privacy/) |
| openrouteservice (HeiGIT) | Only as long as needed, no number given | [HeiGIT](https://heigit.org/) |
| Geoapify | Successful requests generally for at most 24 hours, EU data centres | [Privacy policy](https://www.geoapify.com/privacy-policy/) |
| overpass.private.coffee | Web server logs with IP address (our server's) for up to 48 hours | [Privacy policy](https://private.coffee/privacy.html) |
| overpass-api.de | Nothing found. **Open** | — |
| Superwall | No period for app user data found. **Open** | [Privacy policy](https://superwall.com/legal/privacy-policy) |
| Wikimedia | Receives the phone's IP address. Own policy applies. | [Privacy policy](https://foundation.wikimedia.org/wiki/Policy:Privacy_policy) |
| Apple | Own privacy policy applies | — |

Three Gemini calls still miss `store: false`: the first reading of the request
(`backend/src/parseIntent.js`), packing tips
(`backend/src/preparation/preparationEndpoint.js`) and
`backend/src/llmPlanning/adapters/selectedIntentPlanningAdapter.js`. Until that is
fixed, these requests are also readable in the project's AI Studio logs. The chat with
Buddy sets it. A route planned from the chat still passes through the first of the three.

## 4. How a person deletes data

| Data | How | What happens |
|---|---|---|
| Saved route, trip, packing list | Delete it in the app, or remove the app | Gone from the phone. Saved routes and trips are excluded from device backups. |
| Conversation with Buddy | In the conversation: More → Start over → Forget this talk. Or delete the trip, or remove the app. | Gone from the phone (`Talks/talks.json`, protected, excluded from backups). There is no time limit: a conversation without a trip stays until then. Lines beyond 60 drop out. Turning off online planning or deleting the account does not delete it. Copies at Google run out after 55 days. |
| Trail Profile, settings | Change or delete it in Profile, or remove the app | May be part of a device backup until then |
| Free-route marker | Cannot be deleted in the app | One random route ID stays in the Keychain, also after the app is removed. It never leaves the phone. |
| Account | Profile → Account → Delete account, confirm with Apple | The server revokes the Apple tokens, then deletes the account and its sessions in one transaction. It also leaves shared trips, should any exist. |
| App Attest record | Automatic after 12 months without use, or by email to the contact in the privacy policy | By email it is hard to find the right record, because it holds no name |
| Superwall data | By email. The owner asks Superwall to delete the random user ID. | Process not written down yet. **Open** |
| Subscription | Apple Account | Independent of the Wanderful account |
| Data at Google, GraphHopper, Geoapify | Runs out after the periods above | No identity attached, so no single person can be found |
| Early access list | Link in every email, or by email | Brevo removes the address; a block entry may stay |

**Checked in the code:** account deletion asks for a fresh Apple confirmation,
deletes the account row and removes its sessions through the foreign key.
**Not covered by it:** App Attest record, Superwall ID, database backups, and data
on the phone. The privacy policy says so. Removing the app does not delete the
account. Notices that Apple sends when someone ends the sign-in in their Apple
Account are not received, so the account stays until it is deleted in the app.

## 5. Website

| Data | Recipient | Kept for |
|---|---|---|
| Server logs: IP address, page, browser | Vercel | Vercel contract |
| Visit counts without cookies | Vercel Web Analytics | Visit hash at most 24 hours |
| Early access list: email, times of sign-up and confirmation, IP address | Brevo | Until unsubscribed |
| Email to the contact address | Zoho | Until dealt with |

## 6. Open points

1. Record the network traffic of the release build once (device test) and compare it
   with table 1, above all Superwall at app start.
2. Ask Superwall in writing what it stores, for how long, and on which transfer basis.
   Sign its data processing agreement.
3. Confirm the log and backup periods in the Vercel and Supabase accounts.
4. Add `store: false` to the three Gemini calls above.
5. Decide whether Gemini needs the exact start. A start rounded to about 1 km may be
   enough, but that needs a planning test. The privacy policy would then change too.
6. Write down how a deletion request by email is handled.
7. Before the chat with Buddy goes live: paste the permission text from
   [the handoff](../handoff/launch-privacy.md), publish the hidden sections on both
   privacy pages and the help page, and compare these rows with the merged code.
8. Chat messages are free text. Buddy is told to ask how fit everybody is, which invites
   health details about the person and about friends (Art. 9 GDPR). The handoff proposes
   a narrower question. The policy asks people to leave health out. Ask a lawyer whether
   that is enough.
9. Before shared trips go live: new permission text and version, a section in the privacy
   policy, a retention period, and a new look at the App Store answers.
