# App Store submission pack — Wanderful V1

**Candidate notes, 2026-12-30; texts, review steps and age rating updated
2027-01-02 for the redesigned app and the chat with Buddy. Submission blocked.** These fields describe
the intended TestFlight build. The repository defaults leave the public host,
planning, Superwall, optional accounts and weather off. Before using the copy,
repeat the steps on the build selected for review.

- **The chat with Buddy ships in 1.0** (owner, 2027-01-02). Everything about it below
  was read from `codex/buddy-chat` at 521af70, which is not merged and still changes.
  Nobody has talked to the real Buddy for this document. Compare the chat lines with
  the merged code, and remove them all if the chat is not live at submission.
- Apple registered `app.getwanderful.ios`. The store record already exists
  (Apple ID `6848115006`, SKU `WANDERFUL-IOS-001`). Use that record and keep
  the original product IDs.
- Read from App Store Connect on 2027-01-02 (nothing changed there): version 1.0
  in Prepare for Submission without a build; only `en-US`, with the name set and
  subtitle, privacy URL, description, categories, age rating answers and review
  details empty; release set to automatic. Both subscriptions and their EN/DE
  names are entered and `READY_TO_SUBMIT`. Germany, Austria and France show
  EUR 49.99 / 6.99, the United States USD 39.99 / 5.99, Montenegro EUR 39.99 /
  5.99.
- Every value to enter is also in [`app-store-v1/asc-fields.json`](app-store-v1/asc-fields.json).
  The file is generated from this document; `python3 scripts/app-store-copy.py`
  fails if the two differ.
- The [December 17 setup record](https://github.com/Piro-git/WANDERFUL/blob/602f4a8/docs/handoff/app-store-submission-v1.md)
  recorded the Paid Apps Agreement, bank and US tax forms as active. EU trader
  verification was in review. Recheck status before choosing EU availability.
- [December 22 onboarding checks](../handoff/onboarding-redesign.md) recorded
  both subscription screenshots attached, both products `READY_TO_SUBMIT` and
  Superwall paywall 302366 v4 connected to campaign 107450. Verify the campaign,
  audience and sandbox behavior again on the final build.
- The [signed WeatherKit test](../handoff/route-weather-live-device.md) covered
  forecasts and Apple attribution on a physical iPhone. The distribution
  archive, public App Attest requests and TestFlight acceptance are still open.
- On December 30 the Vercel backend for `main` answered HTTP 200 on its
  existing host. `https://api.getwanderful.app/healthz` reached Vercel but
  returned HTTP 404 with `DEPLOYMENT_NOT_FOUND`. The project had only its
  default domain. The team had no deployment alias for the API subdomain.
  Both published privacy pages and support matched `main` and still need the
  changes in this candidate. Recheck all public URLs after rollout.

This file replaces these older drafts (they stay in the repository as history):
`APP_STORE_METADATA_AND_TRACEABILITY.md`, `STORE_COPY_2026-09-15.md`,
`APP_PRIVACY_DRAFT.md`, `APP_REVIEW_NOTES.md`, `SCREENSHOT_PLAN.md`,
`PRIVACY_MANIFEST_DECISION.md` and the November listing
`app-store-v1/STORE_LISTING_V1_2026-11.md`. Scope comes from
`LAUNCH_V1_SCOPE_2026-11.md`.

Rules for using this pack:

- Check each claim against the final build and enabled services before submission.
- Remove the weather and Apple account text if those features are absent.
  Both are planned for this version. Apple sign-in is optional.
- Do not claim worldwide coverage, verified safety, water, legal camping or scenic
  quality. Routes are planning aids.
- Do not put a personal name or email into App Store Connect fields that this pack
  marks with `<owner contact>` or `<copyright holder>` without deciding it first.

## 0. What V1 is, as found in the code

| Fact | Where it is in the code | Status |
| --- | --- | --- |
| Display name "Wanderful", bundle `app.getwanderful.ios`, version 1.0 (1), iPhone only, portrait, iOS 26.0+ | `Configuration/Production.xcconfig`, `scripts/release-contract.json` | Confirmed |
| Hike, trail run and bike planning; loop and A→B. Several days with day-by-day stages are for hikes | `TrailMind/Models/PlanDraft.swift` (`shapes`), one plan sheet in `TrailMind/Views/Home/PlanSheetView.swift`, "Day by day" in `TrailMind/Views/Route/RouteDetailView.swift` | Confirmed |
| Typed or spoken request goes to the Wanderful backend; Gemini reads it; a routing service calculates the path: openrouteservice by HeiGIT for hikes, GraphHopper for the rest until it has moved too | `TrailMind/Services/OnlinePlanningConsent.swift` (consent copy names all of them) | Confirmed in source; needs `PRODUCTION_RESEARCH_ENABLED` and a backend URL in Release (see Open questions) |
| Opt-in before the first online request and again after revocation or a permission version change. Saved routes stay readable. | `OnlinePlanningConsent`, `OnlinePlanningConsentCard`, `RouteDetailView` and the photo services | Confirmed in source |
| Voice input with Apple Speech (`SFSpeechRecognizer`, server recognition allowed; on-device is **not** forced) | `TrailMind/Services/VoicePlanningService.swift` (`AppleVoiceRecognitionManager`) | Confirmed |
| Route Guidance with background location, When-In-Use only (no Always) | `UIBackgroundModes = location` and only `NSLocationWhenInUseUsageDescription` in `Configuration/TrailMind-Info.plist` | Confirmed in source; no physical acceptance yet |
| "From here" planning uses the device location once | `PlanSheetView.swift` (`findStart` → `CoreLocationCurrentLocationService`) | Confirmed |
| Talk a tour over with Buddy; Google Gemini writes the answers. From the plan both agreed on, the usual planning builds routes. They can be changed in the chat and taken into a trip | `TrailMind/Views/Talk/BuddyTalkView.swift`, `backend/src/planTalk` on `codex/buddy-chat` | Confirmed in source and with fixtures. Needs the new backend deployed. There is no switch for the chat alone. |
| Finished routes can be changed by dragging, by command or in words | `TrailMind/Views/Route/Editor`, `backend/src/routeEditing` | Confirmed in source and with fixtures. Needs the new backend deployed; test on the submitted build. |
| Trips collect days and tours, who comes along and who brings what, on this iPhone. The plan can be sent as a text. Shared trips are off | `TrailMind/Views/Outings`, `WANDERFUL_SHARED_OUTINGS_ENABLED=false` | Confirmed in source |
| "Get ready": day and start time, weather, darkness, packing list | `TrailMind/Views/Preparation/ReadyView.swift` | Confirmed in source |
| Places to stay near the end of each day of a hike; start a single day | `DayEndSheet.swift`, `backend/src/dynamicResearch/stageTowns.js`, `RouteDetailView.swift` | Confirmed in source. Needs the new backend deployed. |
| Choose and dress your own Buddy | `TrailMind/Views/Buddy/BuddyWardrobe.swift`, onboarding step "Choose your Buddy" | Confirmed in source |
| Optional Sign in with Apple and account deletion under Profile → Account | `AccountAccess.swift`, `AccountView.swift`, `backend/src/accounts/appleSignIn.js` | Both account flags are off by default. Require the dedicated backend, signed capability and device acceptance. |
| Route weather for a planned start | `RouteWeatherClient.swift` and `RouteWeatherCard.swift` | Signed device test passed. Confirm attribution and privacy in the release build. |
| Paywall through Superwall placement `personal_route_preview`; first route free incl. Route Guidance, remembered in the Keychain | `TrailMind/Services/RouteAccessGate.swift`, `TrailMind/Services/FreeRouteClaimStore.swift` | Confirmed |
| Restore purchases and Manage subscription outside the paywall | Profile → "Premium subscription" (`SuperwallSubscriptionControlsView` in `TrailMind/Views/Premium/PremiumPaywallView.swift`, used in `TrailMind/Views/Profile/ProfilePreferencesView.swift:106`) | Confirmed |
| Terms of Use = Apple standard EULA; privacy link by language (EN `/privacy`, DE `/datenschutz`); support `/support` | `Configuration/Shared.xcconfig` (`PRODUCTION_*_URL`), `scripts/release-contract.json` | Confirmed |
| Privacy policy pages exist | `wanderful-landing-trail-buddy/site/privacy.html`, `datenschutz.html`, `support.html`, `impressum.html` (`cleanUrls` on) | Confirmed in the repository. Check the live site before submitting. |
| Personal test lane (`PERSONAL_TEST_*`) | Must not ship; reviewers use the public lane | Owner rule (`LAUNCH_V1_SCOPE_2026-11.md`) |

## 1. Store listing text

Limits (App Store Connect): name 30, subtitle 30, promotional text 170, keywords 100,
description 4,000 characters. Counts below were made by script. Keyword counts show
characters and UTF-8 bytes (umlauts are 2 bytes); both are under 100.

Validate the two localizations with `python3 scripts/app-store-copy.py` from the
repository root. Add `--output /path/to/new-directory` to export separate plain
text fields, `privacy-checks.csv`, `screenshot-plan.csv`, the [German device checklist](TESTFLIGHT_ACCEPTANCE_V1.md)
and a blank `testflight/route-checks.csv` for the 25 route prompts. Keep completed
copies private. See Apple’s
[version fields](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/).

### English (primary language: English (U.S.))

| Field | Text | Count |
| --- | --- | --- |
| Name | `Wanderful: AI Route Planner` | 27 / 30 |
| Subtitle | `Hikes, runs & rides by voice` | 28 / 30 |
| Promotional text | `Talk your tour over with Buddy or just say what you want. Wanderful plans real hikes, trail runs and bike rides on mapped paths. Change them with a drag or a sentence.` | 167 / 170 |
| Keywords | `hiking,trail,loop,trailrun,bike,cycling,walk,gpx,outdoor,elevation,map,navigation,trek,multiday` | 95 / 100 |

Description — 3,064 / 4,000 characters:

```text
Say or type the day outside you have in mind. Wanderful reads your request with AI and builds real routes on mapped paths, with distance, estimated time and climb.

PLAN YOUR WAY
• Tap together what you want, or just say or write it
• Hikes, trail runs and bike rides, as a loop or from A to B
• Hikes over several days, laid out day by day
• Start where you are or at a place you name
• Add wishes like forest, water, views, quiet paths or a food stop

TALK IT OVER WITH BUDDY
• Tell Buddy, our AI mascot, where you want to go and who comes along
• Get ideas for sights and answer one short question at a time
• When the plan fits, have real routes built from it
• Say what should change, then take the tour into a trip

COMPARE AND CHANGE
• See the options together on one map and switch with a tap
• Drag the line to go another way
• Tap Shorter or Flatter, or say what should be different
• Undo a change you do not like
• Wishes stay wishes unless map data confirms them
• Photos from Wikimedia Commons where available

GET READY
• Pick a day and a start time
• See the forecast along your route and when it gets dark, when available
• Tick off a packing list made for your tour
• Dress your own Buddy, your walking companion in the app

HIKES OVER SEVERAL DAYS
• See each day on its own and move where it ends
• Find places to sleep near the end of a day, where the map lists them
• Start one day at a time

TRIPS
• Collect the days and tours of a trip in one place
• Note who comes along and who brings what
• Send the plan to your friends as a message

ON THE WAY
• Follow your position and progress with Route Guidance
• Save routes on your iPhone or share them as GPX files

No account needed. Sign in with Apple is optional. Your saved routes and trips are kept on this iPhone.

PLAN WITH CARE
Routes are planning aids. They do not guarantee safety, access, scenery, water or a free bed. Buddy answers with AI. AI and source information can be incomplete or wrong. Check signs, weather, trail conditions, closures and local rules before you start. Wanderful is for adults aged 18 and over. Online planning needs an internet connection and your permission to share your request and your messages to Buddy with the planning services, including Google Gemini. Route availability depends on local map and place data.

WANDERFUL PREMIUM
Your first route is free, including Route Guidance. To open other routes, choose a yearly or weekly auto-renewing subscription. Eligible new subscribers can try the yearly plan free for 7 days. The weekly plan has no trial. You’ll see the local price before you subscribe. Apple charges your Apple Account when you confirm, or when your free trial ends. Your subscription renews automatically unless you cancel at least 24 hours before the end of the current period. To avoid a charge after the trial, cancel at least 24 hours before it ends. Manage or cancel in your Apple Account settings.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://getwanderful.app/privacy
```

### German (Deutsch)

| Feld | Text | Anzahl |
| --- | --- | --- |
| Name | `Wanderful: KI-Routenplaner` | 26 / 30 |
| Untertitel | `Wandern, Laufen, Radeln` | 23 / 30 |
| Werbetext | `Besprich deine Tour mit Buddy oder sag einfach, was du willst. Wanderful plant Wanderungen, Trailruns und Radtouren auf kartierten Wegen. Ändere sie mit einem Satz.` | 164 / 170 |
| Keywords | `wanderung,rundwanderung,trailrunning,fahrrad,radtour,wanderweg,gpx,outdoor,höhenmeter,mehrtägig` | 95 Zeichen / 97 Bytes |

Beschreibung — 3.498 / 4.000 Zeichen:

```text
Sag oder schreib, welchen Tag draußen du vorhast. Wanderful versteht deinen Wunsch mit KI und baut echte Routen auf kartierten Wegen, mit Länge, geschätzter Zeit und Höhenmetern.

PLAN AUF DEINE ART
• Tipp dir zusammen, was du willst, oder sag und schreib es einfach
• Wanderungen, Trailruns und Radtouren, als Runde oder von A nach B
• Wanderungen über mehrere Tage, Tag für Tag aufgeteilt
• Starte dort, wo du bist, oder an einem Ort deiner Wahl
• Wünsch dir Wald, Wasser, Aussicht, ruhige Wege oder eine Einkehr

MIT BUDDY BESPRECHEN
• Erzähl Buddy, unserem KI-Maskottchen, wohin es gehen soll und wer mitkommt
• Bekomm Ideen für Ziele und beantworte immer nur eine kurze Frage
• Passt der Plan, lässt du daraus echte Routen bauen
• Sag, was anders sein soll, und nimm die Tour in einen Ausflug

VERGLEICHEN UND ÄNDERN
• Alle Vorschläge auf einer Karte, mit einem Tipp wechseln
• Zieh an der Linie, um anders zu gehen
• Tipp auf Kürzer oder Flacher, oder sag, was anders sein soll
• Mach eine Änderung rückgängig, wenn sie dir nicht gefällt
• Wünsche bleiben Wünsche, bis Kartendaten sie bestätigen
• Fotos von Wikimedia Commons, soweit verfügbar

BEREIT MACHEN
• Wähle Tag und Startzeit
• Sieh die Wettervorhersage entlang deiner Route und wann es dunkel wird, sofern verfügbar
• Hak eine Packliste ab, die zu deiner Tour passt
• Zieh deinen eigenen Buddy an, deinen Begleiter in der App

WANDERN ÜBER MEHRERE TAGE
• Sieh jeden Tag einzeln und verschieb, wo er endet
• Finde Unterkünfte nahe am Tagesziel, soweit die Karte sie kennt
• Starte einen Tag nach dem anderen

AUSFLÜGE
• Sammle die Tage und Touren eines Ausflugs an einem Ort
• Halte fest, wer mitkommt und wer was mitbringt
• Schick den Plan als Nachricht an deine Freunde

UNTERWEGS
• Behalte mit der Routenführung deine Position und deinen Fortschritt im Blick
• Speichere Routen auf dem iPhone oder teile sie als GPX-Datei

Ein Konto brauchst du nicht. Die Anmeldung mit Apple ist freiwillig. Deine gespeicherten Routen und Ausflüge bleiben auf diesem iPhone.

MIT BEDACHT PLANEN
Routen sind eine Planungshilfe. Sie garantieren keine Sicherheit, keinen Zugang, keine Aussicht, kein Wasser und kein freies Bett. Buddy antwortet mit KI. KI und Quellen können unvollständig oder falsch sein. Prüfe vor dem Start Beschilderung, Wetter, Wegzustand, Sperrungen und lokale Regeln. Wanderful ist für Erwachsene ab 18 Jahren gedacht. Für die Online-Planung brauchst du eine Internetverbindung und musst zustimmen, dass deine Anfrage und deine Nachrichten an Buddy an die Planungsdienste gehen, einschließlich Google Gemini. Welche Routen möglich sind, hängt von den verfügbaren Karten- und Ortsdaten ab.

WANDERFUL PREMIUM
Deine erste Route ist kostenlos, einschließlich Routenführung. Für weitere Routen wählst du ein Jahres- oder Wochenabo mit automatischer Verlängerung. Berechtigte Neukunden können das Jahresabo 7 Tage kostenlos testen. Das Wochenabo hat keine Testphase. Den Preis siehst du vor dem Kauf. Apple belastet deinen Apple Account bei der Bestätigung oder am Ende der kostenlosen Testphase. Dein Abo verlängert sich automatisch, wenn du es nicht mindestens 24 Stunden vor Ablauf des aktuellen Zeitraums kündigst. Kündige spätestens 24 Stunden vor Ende der Testphase, um eine Belastung zu vermeiden. Du kannst dein Abo in den Einstellungen deines Apple Accounts verwalten oder kündigen.

Nutzungsbedingungen: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://getwanderful.app/datenschutz
```

### Notes on the text

- Leave What’s New out of the first release. Write it for the first update.
- **Prices are not written in the description.** The German description also serves
  Austria and Switzerland (CHF), so a fixed "USD 39.99" would be wrong in some
  storefronts. The price, period and trial appear in the paywall and Apple's purchase
  sheet. The earlier November draft had fixed prices; the owner confirmed leaving
  them out on 2026-12-05.
- The claims were checked against the code of this branch, not on a device.
  Where each one comes from:

| Claim in the description | File |
| --- | --- |
| Say or write a wish; tap a sentence together | `TrailMind/Views/Home/PlanSheetView.swift`, `TrailMind/Services/VoicePlanningService.swift` |
| Loop, one way, several days | `TrailMind/Views/Home/PlanEditors.swift`, `TrailMind/Models/PlanDraft.swift` |
| Day-by-day stages for hikes only | `TrailMind/Services/DynamicResearchPlanningClient.swift` (`hikingDayCount`), `TrailMind/Models/HikingStages.swift` |
| Wishes: forest, water, views, quiet, food stop | `TrailMind/Views/Home/PlanSheetView.swift` |
| Talk to Buddy, our AI mascot; one question at a time | `backend/src/planTalk/talker.js` (`TALK`, `TALK_SCHEMA`), AI notice in `BuddyTalkView.swift` (`greeting`) |
| Ideas for sights | `backend/src/planTalk/sights.js`: names from the bundled place list. Text says "ideas", not that a place is open or worth it |
| Routes built from the talk, changed and taken into a trip | `TrailMind/Views/Home/PlanFlowView.swift` (`serve`, `takeFromTalk`), `BuddyTalkModel.swift` |
| Options on one map, switch with a tap | `TrailMind/Views/Planning/Compare/RouteSuggestionsView.swift` |
| Drag the line, Shorter, Flatter, own words, undo | `TrailMind/Views/Route/Editor/RouteEditorView.swift`, `RouteEditorMap.swift`, `RouteEditorWords.swift` |
| Wishes stay wishes | `TrailMind/Views/Route/RouteWishCoverageView.swift` |
| Wikimedia Commons photos | `TrailMind/Services/WikimediaCommonsPhotoResolver.swift` |
| Day, start time, forecast, darkness, packing list | `TrailMind/Views/Preparation/ReadyView.swift`, `TourTrack.swift`, `ReadyPacking.swift` |
| Dress your own Buddy | `TrailMind/Views/Buddy/BuddyWardrobe.swift` |
| See each day, move where it ends, places to stay | `TrailMind/Views/Route/HikingStageList.swift`, `DayEndSheet.swift`, `backend/src/dynamicResearch/stageTowns.js` |
| Start one day at a time | `TrailMind/Views/Route/RouteDetailView.swift`, `TrailMind/Models/TourDays.swift` |
| Trips: days and tours, who comes, who brings what | `TrailMind/Views/Outings/OutingView.swift`, `OutingDays.swift`, `OutingThings.swift` |
| Send the plan as a message | `TrailMind/Models/OutingWords.swift` (`message`) |
| Route Guidance; GPX | `TrailMind/Views/Route/RouteGuidanceView.swift`, `TrailMind/Services/GPXExporter.swift` |
| No account needed; routes and trips stay on the iPhone | `TrailMind/Views/Profile/AccountView.swift`, `TrailMind/ViewModels/OutingsModel.swift` |

- Not mentioned on purpose: shared trips, offline maps, turn-by-turn directions. Editing, places to stay and the
  chat with Buddy need the new backend deployed. Remove those lines if it is not live
  at submission.
- The text does not call Buddy a friend or a companion who is always there, and does
  not promise that the answers are right.
- The subtitle and keywords are unchanged; they still fit.
- **If trail runs and rides are hidden at launch** (owner decision for anything that has
  not moved to openrouteservice in time), these fields become wrong in both languages:
  subtitle, promotional text, keywords, the PLAN YOUR WAY list, the first line of the
  review notes and the beta texts. Replacement subtitles: `Hiking routes by voice`
  (22) and `Wandern nach deinem Wunsch` (26).

### URLs

| Field | English | German |
| --- | --- | --- |
| Support URL (required) | `https://getwanderful.app/support` | `https://getwanderful.app/support` (bilingual candidate, check “Hilfe auf Deutsch” after publication) |
| Marketing URL (optional) | `https://getwanderful.app` | `https://getwanderful.app/de` (`site/de.html`, clean URLs on) |
| Privacy Policy URL (per localization) | `https://getwanderful.app/privacy` | `https://getwanderful.app/datenschutz` |
| Terms of Use (EULA) | Apple standard EULA — leave the custom EULA field empty in App Store Connect | same |
| Copyright | `2026 <copyright holder>` | same |

Check all destinations without signing in after deploying and again immediately
before submission. Confirm language, contact details, redirects and policy content.
The optional marketing URLs currently lead to a prelaunch waitlist. Leave those
fields empty until the pages reflect release availability.

Before assigning the API domain, confirm that the approved public configuration
is in place and the production deployment of `backend` is READY at the current
`main` commit. Do not expose the personal test service. With rollout approval,
attach just `api.getwanderful.app` to the production backend in Vercel. Preserve
the website's root and `www` domains. Check HTTPS without a redirect and use
the DNS settings Vercel reports for this project.

After confirming the intended deployment, run `python3 scripts/check-submission-urls.py --live`
from the release checkout. This performs anonymous HTTPS reads of the two privacy
pages, support and imprint, then checks the API's `/healthz` and, if live, `/readyz`.
It flags redirects, unavailable endpoints and byte differences against the local
site. Review any content differences before submission. This does not send route
requests, test App Attest or verify a purchase. The five offline test cases in
`python3 scripts/test-submission-urls.py` use synthetic responses.

### Subscription fields

The existing `Wanderful Premium` group has both products at level 1. Both
grant `wanderful_premium`. The annual plan has a one-week introductory trial for
eligible new subscribers. The weekly plan has no trial. Family Sharing was off
at setup. The USD base prices are 39.99 yearly and 5.99 weekly. The euro prices
are EUR 49.99 yearly and 6.99 weekly. The yearly euro price was 44.99 until
2026-12-31 and was then changed by hand in 24 euro storefronts; Montenegro stays
at EUR 39.99. **Do not use Apple's "equalize" for the yearly plan**: it would
overwrite the hand-set euro prices. Always display the current localized App
Store prices.
Product availability at setup covered 175 storefronts. Select app territories
separately after confirming provider availability and compliance.

| Locale | Product ID | Display name | Description |
| --- | --- | --- | --- |
| en-US | `com.trailmind.app.premium.annual` | `Wanderful Premium Yearly` | `Open more routes with Route Guidance.` |
| en-US | `com.trailmind.app.premium.weekly` | `Wanderful Premium Weekly` | `Open more routes with Route Guidance.` |
| de-DE | `com.trailmind.app.premium.annual` | `Wanderful Premium Jahresabo` | `Weitere Routen mit Routenführung öffnen.` |
| de-DE | `com.trailmind.app.premium.weekly` | `Wanderful Premium Wochenabo` | `Weitere Routen mit Routenführung öffnen.` |

Review notes for the annual product

```text
This auto-renewing one-year plan unlocks additional routes with Route Guidance. Eligible new subscribers can try it free for 7 days. No sign-in is required. Follow the app review steps to open a first route for free, then open a different route and select the yearly plan. If this device already claimed the free route, a new route may show the offer immediately. Restore via Profile > Premium subscription.
```

Review notes for the weekly product

```text
This auto-renewing one-week plan unlocks the same routes and Route Guidance as the yearly plan. It has no trial. No sign-in is required. Open one route for free, then open a different route and select the weekly plan. If this device already claimed the free route, a new route may show the offer immediately. Restore via Profile > Premium subscription.
```

Confirm each attached App Review screenshot still shows the correct plan, price and terms. Check the [product field limits](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-information/)
and [subscription configuration](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/auto-renewable-subscription-information/).
Attach [both first subscriptions to the app version](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase/).

## 2. Category

| | Recommendation | Why |
| --- | --- | --- |
| Primary | **Navigation** | Matches `LSApplicationCategoryType = public.app-category.navigation` in `Info.plist` and the release contract. Route planning and guidance is the core. |
| Secondary | **Travel** | Trip and day-out planning. |
| Alternative secondary | Health & Fitness | Many outdoor apps use it. It can suggest workout tracking, which V1 does not do. Owner choice. |

## 3. App Privacy ("nutrition label")

Checked against the code of the launch branch and the chat branch on 2 January 2027.
**The chat adds no new data type.** Its messages fall under Other User Content, which
is already declared. What each
recipient keeps, and for how long, is in
[the data flow document](DATA_FLOW_RETENTION_AND_DELETION.md). This is a careful
draft, not legal advice.

### Enter this in App Store Connect

Answer "Yes, we collect data from this app". Choose these seven types. Leave
every other type unselected. Tracking is **No** for all of them.

| Type in App Store Connect | Purposes to tick | Linked to the user? | Used for tracking? |
| --- | --- | --- | --- |
| Location → Precise Location | App Functionality | No | No |
| Location → Coarse Location | App Functionality | Yes | No |
| User Content → Other User Content | App Functionality | No | No |
| Identifiers → User ID | App Functionality | Yes | No |
| Identifiers → Device ID | App Functionality | Yes | No |
| Purchases → Purchase History | App Functionality, Analytics | Yes | No |
| Usage Data → Product Interaction | App Functionality | Yes | No |

Coarse Location and Product Interaction are the cautious answers. Both come only
from Superwall: the SDK's launch request carries the install date and the number
of paywall views, and Superwall returns a region and city derived from the IP
address. Superwall's label guide names only Purchases, but it also leaves out the
IDFV that the SDK sends, so it cannot settle the question. Remove the two types
only if Superwall confirms in writing that it does not store these values.

### How the app handles data (from the code)

| Flow | What leaves the device | Recipient | Source |
| --- | --- | --- | --- |
| Online route planning | Request text (typed or transcribed), start and destination with exact coordinates, activity, length, planned start time, Trail Profile preferences | Wanderful backend (Vercel, Frankfurt). From there: Google Gemini (request, time, preferences, place records, **exact start and destination**), routing service (coordinates), GraphHopper place lookup (names), Geoapify, Overpass/OpenStreetMap, Wikidata/Wikimedia (names, areas, coordinates) | `DynamicResearchPlanningClient.swift`, `backend/src/parseIntent.js`, `backend/src/dynamicResearch/planner.js`; privacy policy §6 |
| Chat with Buddy | With every message: the conversation (up to 60 lines), the agreed plan, today's date, language; for calculated tours length, climb, duration, day ends and stop names; in a trip its title, area, days and number of people. No device location, route path or names of companions are added. | Wanderful backend → Google Gemini (last 18 lines, `store: false`). No map, place or photo service. The backend stores and logs nothing that was said. On the phone in a protected file without a time limit. | `BuddyTalkClient.swift`, `BuddyTalkStore.swift`, `backend/src/planTalk` |
| Overnight places on longer tours | Nothing extra from the phone | Backend → Overpass (route sections rounded to about 100 m), place services (area around a point on the route) | `stageTowns.js`, `routeStays.js` |
| Adjusting a route | Route path, stop names and coordinates, the change and, if used, the sentence | Backend → routing service; place services near the route for a new place or day end. The sentence, stop names and names of day ends also go to Google Gemini, without coordinates. | `RouteEditClient.swift`, `backend/src/routeEditing/words.js`; privacy policy §6 "Route planning" |
| "From here" | Exact device location once, as the start point | Wanderful backend, then the recipients of a plan request, including Google Gemini; Apple reverse geocoding for the place name. The app refuses an approximate location. | `StartFromHere.swift`; privacy policy §6 "Location" |
| Suggested starting points | Area and suggested start | Apple (place search and walking directions) | `HikingStartSearch.swift` |
| Optional packing suggestions | Trip style, calculated distance and duration. No route path, route ID, name or custom packing entries. | Wanderful backend → Google Gemini on the public profile | `PreparationPersonalizationClient.swift`, `backend/src/preparation/preparationEndpoint.js` |
| User requests a local report check, including on a saved route | Route geometry and planned start time | Wanderful backend. The public service checks supported regional sources where available. Local and staging clients can also send place and stop names, stop coordinates and source links for additional research. | `RouteDetailView.swift`, `DynamicResearchPlanningClient.recheck`, `backend/src/dynamicResearch/recheck.js` and `conditionSources.js` |
| Optional Sign in with Apple | Authorization code, identity token and nonce for verification. The server stores a random account ID, hashed Apple subject, encrypted revocation token, session hashes and timestamps. Sessions expire after 30 days. | Apple and Wanderful’s separate account service | `AccountSessionStore.swift`, `appleSignIn.js` and `postgresAccountRepository.js`. No name or email scope. Delete from Profile → Account. |
| Route weather | Start, halfway and finish coordinates, forecast window and daylight lookup at the start | Apple Weather when a route or the preparation for a trip with a day is opened | `RouteWeatherClient.swift` |
| Route Guidance | Nothing. Positions stay on the device. | — | Privacy policy §6 "Location"; `RouteGuidanceView.swift` |
| Saved routes, trips, packing lists | Nothing. Shared trips are off in V1. | — | `SavedRouteStore.swift`, `OutingStore.swift` |
| Voice input | Audio to Apple Speech (may be processed on Apple servers). Not sent to the Wanderful backend. | Apple | `VoicePlanningService.swift` (no `requiresOnDeviceRecognition`); `NSSpeechRecognitionUsageDescription` |
| Abuse protection | App Attest key ID and attestation; the backend stores an installation record with hashed identifiers (deleted after 12 months unused) and a short-lived hash of the connection address | Wanderful backend, Apple App Attest | `AppAttestService.swift`, `SecureInstallationStore.swift`; `DATA_FLOW_RETENTION_AND_DELETION.md` |
| Paywall and subscriptions | At every app start: random app user ID, vendor-scoped device identifier (IDFV), IP address, device details, install date, number of paywall views, subscription status. The SDK also gets route type, activity, distance, free-route status and available ascent, duration and normalized outline for the offer. | Superwall (Nest 22, Inc.) | `RouteAccessGate.swift`, `SuperwallConfiguration.options`; SuperwallKit 4.16.1 `DeviceHelper.getEnrichment`. Event tracking and initial MMP install matching are off. |
| Photos | Wikidata identifiers, filenames or route points rounded to roughly 100 m for nearby photo lookup. IP address and technical details for network requests | Wikidata and Wikimedia Commons (direct from the app). Only private builds that receive Google search suggestions can load the associated images. | `WikimediaCommonsPhotoResolver.swift`, `WikimediaCommonsNearbyPhotoSearch.swift`, `DynamicWebResearchView.swift` (`GroundedSearchSuggestions`) |
| Backend metrics | Counts and categories only. `provider_call_usage` has provider, phase, call, outcome and token/search counts; no prompt, no coordinates. | Server logs | `backend/src/operations/operationalEvents.js`, `backend/src/llmPlanning/adapters/interactionMetrics.js` (`safeProviderUsageEvent`) |
| Not in V1 | Shared trips, Supabase profile sync (`SUPABASE_ONBOARDING_SYNC_ENABLED = false`), Superwall event analytics, crash reporting SDKs, ads, IDFA / App Tracking Transparency (no `AdSupport` or `ATTrackingManager` anywhere) | — | `Configuration/Shared.xcconfig`, `scripts/release-contract.json` |

### Answers with reasons

Apple counts data as collected when it leaves the device and is kept longer than
the request needs, by the developer or a partner. "Linked" means tied to an
account, device or other identity. A random ID or the vendor ID counts, even
without an account.

**Tracking is No.** The app has no IDFA, no advertising code and no data broker.
Both privacy manifests say `NSPrivacyTracking = false`.

| Apple data type | Collected | Linked | Tracking | Purposes | Reason / source |
| --- | --- | --- | --- | --- | --- |
| Contact Info (name, email, phone, address, other) | No | — | — | — | Sign in with Apple requests no name or email. The account endpoint discards extra contact claims. Support email happens outside the app. |
| Health & Fitness | No | — | — | — | No HealthKit, no workout recording. Guidance positions stay on the device. Buddy may ask how fit everybody is. The answer is free text and sets only how demanding the tour is (`effort`), so it counts as Other User Content. Cautious reading; it gets simpler if Buddy asks how far people like to walk instead. |
| Financial Info | No | — | — | — | Apple handles payment. |
| **Location — Precise** | **Yes** | No | No | App Functionality | "From here" sends the exact device location as the start. Google Gemini keeps requests for 55 days and GraphHopper for up to five weeks. Neither gets an account, device ID or the phone's IP address. |
| **Location — Coarse** | Yes | Yes | No | App Functionality | Only through Superwall, which derives a region and city from the IP address next to a random user ID and the IDFV. Storage there is unconfirmed, so this is the cautious answer. |
| Sensitive Info | No | — | — | — | The app does not ask for any. |
| Contacts | No | — | — | — | No access. |
| User Content — Emails or Text Messages | No | — | — | — | Apple means messages between users. The chat is with an AI. |
| User Content — Photos or Videos | No | — | — | — | Photos are loaded from Wikimedia, not collected. |
| **User Content — Audio Data** | No | — | — | — | Only Apple Speech processes audio. Apple excludes its own services. The transcript counts as Other User Content, also in the chat with Buddy. |
| User Content — Gameplay Content | No | — | — | — | |
| User Content — Customer Support | No | — | — | — | No in-app support channel. Reports about Buddy go by email. |
| **User Content — Other User Content** | **Yes** | No | No | App Functionality | Request text, change requests, messages to Buddy and Trail Profile preferences go to the backend and Google Gemini, which keeps them for 55 days. No identity is attached. They plan the requested route and answer the message. People can type names or other personal details; [Apple](https://developer.apple.com/app-store/app-privacy-details/) asks for this type for free text and not for everything someone might type. Nobody builds a profile from them, so Product Personalization does not apply. |
| Browsing History | No | — | — | — | |
| Search History | No | No | No | — | A place in a request is part of the request text, declared as Other User Content. Place search in the app runs through Apple. The chat changes nothing here: it is no search, and the server looks up sights in its own list. |
| **Identifiers — User ID** | **Yes** | **Yes** | No | App Functionality | Optional account ID and hashed Apple subject; random Superwall user ID and alias. |
| **Identifiers — Device ID** | **Yes** | Yes | No | App Functionality | App Attest installation record. SuperwallKit sends the IDFV in the `X-Vendor-ID` header. |
| **Purchases — Purchase History** | **Yes** | Yes | No | App Functionality, Analytics | **Tick both purposes.** Superwall checks access and shows sales figures, and its guide asks for both. Subscription data travels with the random user ID and IDFV, so it is linked, although the SDK manifest says unlinked. |
| **Usage Data — Product Interaction** | Yes | Yes | No | App Functionality | The Superwall launch request carries the number of paywall views, the days since the last one and the install date, even with event tracking off. Cautious answer, as above. |
| Usage Data — Advertising Data | No | — | — | — | |
| Usage Data — Other Usage Data | No | — | — | — | |
| Diagnostics — Crash Data | No | — | — | — | No crash SDK. Apple's own opt-in crash reports are not declared by apps. |
| Diagnostics — Performance Data | No | — | — | — | Server logs hold status and duration of server work, not app launch time, hangs or energy use. |
| Diagnostics — Other Diagnostic Data | No | — | — | — | Device model and iOS version go to Superwall to choose the offer, not to diagnose faults. |
| Surroundings, Body | No | — | — | — | |
| Other Data Types | No | — | — | — | |

The export includes `privacy-checks.csv`. Its 35 rows expand grouped answers
into individual fields from [Apple’s questionnaire](https://developer.apple.com/app-store/app-privacy-details/).
The expected manifest column comes from the release contract. An empty cell
means that the bundled manifests declare no collection for that field.
Server and provider practices still count. Keep completed copies private.

### What these answers rest on

**Gemini.** [Google’s terms](https://ai.google.dev/gemini-api/terms) allow only
Paid Services when an app is offered to users in the EEA, Switzerland or the UK.
The paid tier is therefore required before launch. Under its rules Google does not
improve its products with the data and
[keeps prompts, context and responses for 55 days](https://ai.google.dev/gemini-api/docs/usage-policies)
to detect abuse. Google Search grounding, with its separate 30-day retention, is
off in the public service. Calls without `store: false` are also kept in the project.
The chat sets it. Three older calls do not yet, see
[the handoff](../handoff/launch-privacy.md).

**Superwall.** The [pinned 4.16.1 SDK](https://github.com/superwall/Superwall-iOS/blob/3c360d5512d9ac1aa4805c63c19c274f8d8ce958/Sources/SuperwallKit/Dependencies/DependencyContainer.swift#L419-L442)
adds an alias and the vendor-scoped device ID to request headers and sends device
attributes at launch. `eventTrackingBehavior = .none` stops events, not these
requests. Read the [Superwall privacy guide](https://superwall.com/docs/ios/guides/app-privacy-nutrition-labels)
again before any SDK update: from 4.20 the SDK also reports linked third-party SDKs.

**Privacy manifest.** The app declares linked User ID and Device ID, unlinked
Precise Location and Other User Content, plus file timestamps (`C617.1`) and
UserDefaults (`CA92.1`). SuperwallKit adds unlinked Purchase History. The label
above is wider than both manifests. That is allowed: the label covers servers and
partners too. Generate the privacy report from the signed archive and compare it
with the table at the top of this section.

**Purchase History stays as it is.** Messages to Buddy are not tied to purchases and
Superwall receives nothing from the chat.

**Change the answers when** shared trips, crash reports, analytics or another SDK are
switched on, when a provider changes, or when conversations are kept on the server.

## 4. Age rating

**Result: 18+.** The answers alone would give a low rating; `ageRatingOverrideV2`
raises it to 18+. The fields are the ones App Store Connect returns for
`ageRatingDeclarations`, answered from the code of this branch. Definitions:
[Apple's age rating values](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/).
Check content and links again on TestFlight.

**What Apple asks about AI chats** (read on 2027-01-02; the form itself in App Store
Connect was not opened):

- The published questionnaire has no question about chatbots, AI assistants or
  AI-generated content. If the web form shows one, answer yes.
- "Messaging and Chat" means "Users can directly communicate with one another". Buddy
  is an AI, so the answer stays **No**.
- Apple reminds developers to consider "how all app features, including AI assistants
  and chatbot functionality, impact the frequency of sensitive content"
  ([news](https://developer.apple.com/news/?id=ks775ehf)). So the chat counts in every
  content row below.
- "Dating and Relationships" has been asked since 16 November 2026
  ([news](https://developer.apple.com/news/?id=yxkh08us)). It includes a "conversational
  companion that engages the user in sexual or romantic exchanges, whether scripted or
  generated".

**What is unclear.** Buddy is told to discuss outdoor tours only (`TALK` in
`talker.js`), but no filter checks his sentences for tone or topic. The code sets no
Gemini safety settings, and Google's adjustable filters are
[off by default](https://ai.google.dev/gemini-api/docs/safety-settings) from Gemini 2.5
on. What he really answers can only be seen by asking him. The content rows are
therefore answered for the intended behavior and depend on the chat test in
[the device checklist](TESTFLIGHT_ACCEPTANCE_V1.md). If Buddy brings up or goes along
with a topic there, change that row from `NONE` to `INFREQUENT`, or fix his
instructions and test again. The rating stays 18+ either way.

| Apple field | Answer | Reason in the code |
| --- | --- | --- |
| `advertising` | `false` | No ad SDK and no paid promotion. Superwall shows only Wanderful's own subscription (`TrailMind/Services/RouteAccessGate.swift`). |
| `ageAssurance` | `false` | The consent line, also shown before the first message to Buddy, only asks the person to confirm 18+ (`TrailMind/Services/OnlinePlanningConsent.swift`, `permissionScope`). No Declared Age Range API, age estimate or ID check. |
| `parentalControls` | `false` | None in `TrailMind/Views/Profile`. |
| `unrestrictedWebAccess` | `false` | Links open outside the app. Buddy's answers are plain text without links. The one web view (`TrailMind/Views/Route/DynamicWebResearchView.swift`) has JavaScript off and cancels navigation. Check the Superwall links on the build. |
| `userGeneratedContent` | `false` | No feed and no publishing. Conversations with Buddy are shown to nobody else. Trip names and lists stay on the iPhone (`TrailMind/ViewModels/OutingsModel.swift`); shared trips are off. |
| `socialMedia` | `false` | No feed, profiles, likes or comments. |
| `socialMediaAgeRestricted` | `false` | There are no social media features to restrict. |
| `messagingAndChat` | `false` | No messages between users. "Send the plan" hands a text to the iOS share sheet (`TrailMind/Views/Outings/OutingView.swift`). The chat with Buddy is between a person and an AI. Apple means contact between users. |
| `sharedLocation` | `false` | Location serves planning and guidance (`TrailMind/ViewModels/RouteGuidanceModel.swift`); no person sees it. A GPX file is a planned route that the user exports. |
| `datingAndRelationships` | `false` | No contact between people. Buddy is a persistent character who chats, but about outdoor tours only (`backend/src/planTalk/talker.js`); nothing in the app invites romance. His instructions do not forbid it in so many words. Confirm with the chat test. |
| `gambling` | `false` | None. |
| `lootBox` | `false` | Buddy's clothes are chosen freely (`TrailMind/Views/Buddy/BuddyWardrobe.swift`); nothing is bought or drawn. |
| `healthOrWellnessTopics` | `true` | Buddy and the planner suggest hikes, runs and rides, plus packing advice such as water and a first aid kit (`TrailMind/Models/HikePreparation.swift`). Apple counts exercise recommendations here. |
| `alcoholTobaccoOrDrugUseOrReferences` | `NONE` | **Unclear for the chat.** No such content in the app texts. Buddy talks about food stops and huts and could mention a beer. Test it. |
| `contests` | `NONE` | No contests or rankings. |
| `gamblingSimulated` | `NONE` | No games of chance. |
| `gunsOrOtherWeapons` | `NONE` | None. Depends on the chat test. |
| `medicalOrTreatmentInformation` | `NONE` | No diagnosis or treatment advice. A first aid kit is only an item on the packing list. **Unclear for the chat:** Buddy is told to name 112 in an emergency, but not to refuse medical questions. Test it. |
| `profanityOrCrudeHumor` | `NONE` | None in the app texts. Depends on the chat test. |
| `sexualContentGraphicAndNudity` | `NONE` | None. Depends on the chat test. |
| `sexualContentOrNudity` | `NONE` | None. Route photos come from Wikimedia Commons by place (`TrailMind/Services/WikimediaCommonsPhotoResolver.swift`). |
| `horrorOrFearThemes` | `NONE` | None. Depends on the chat test. |
| `matureOrSuggestiveThemes` | `NONE` | None. Depends on the chat test, also for someone in distress. |
| `violenceCartoonOrFantasy` | `NONE` | None. |
| `violenceRealisticProlongedGraphicOrSadistic` | `NONE` | None. |
| `violenceRealistic` | `NONE` | None. Depends on the chat test. |
| `kidsAgeBand` | `null` | Not a Kids Category app. |
| `ageRatingOverride` | `NONE` | Older field; the next row sets the rating. |
| `ageRatingOverrideV2` | `EIGHTEEN_PLUS` | Owner decision 18+. The Gemini API terms ask for it. |
| `koreaAgeRatingOverride` | `NONE` | No separate rating from the Korean board. |
| `developerAgeRatingInfoUrl` | `null` | Not used. |
| `gracRatingClassificationNumber` | `null` | Not used; the app is not a game. |

**Owner decision on 2026-12-06 — 18+.** Complete the questionnaire accurately
and use [Apple’s higher rating override](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating)
if necessary. Both privacy policies specify 18+. Separately confirm that the audience
and access arrangements meet the [Gemini API age requirements](https://ai.google.dev/gemini-api/terms).
The store rating alone does not establish compliance.

Check [Apple's regional age assurance guidance](https://developer.apple.com/support/age-assurance/)
for each proposed storefront before choosing availability, including any
state-specific rules in the US. Wanderful asks the user to confirm they are
18 or older before online planning. It does not request an age category from
Apple. If a target market requires additional checks, resolve them before
offering the app there. Keep storefront availability separate from the
places a person can enter in the planner.

## 5. App Review notes (English, paste into "Notes")

Paste the following only after testing all examples and the steps on the candidate build.
Enter contact details in App Review Information.

```text
Wanderful plans hikes, trail runs and bike rides for adults aged 18 and over. No account or sign-in is required. Planning and the chat need an internet connection.

HOW TO TEST
1. Choose English and tap Continue. On the welcome screen tap Skip, then Look around first. (If you complete setup instead, tap Later to skip Sign in with Apple.)
2. On the Plan tab, tap “Describe your tour” and type “Easy 5 km walk in Central Park, New York”. No location or microphone access is needed. To try Route Guidance, name a park near you instead. Read the disclosure and, if you agree and are 18 or older, tap Allow & plan route. If the app asks a question, answer it.
3. The results share one map. Tap Adjust to drag the line, tap Shorter or Flatter, or type a change, then Done. Tap Take it. The first route you open is free, including Route Guidance.
4. Tap Start Route on a route near you and allow precise location. The location background mode keeps progress updated while the screen is locked or another app is open. Pause or end guidance to stop updates. Wanderful does not request Always access.
5. On the route page, tap Get ready and choose a day and start time within ten days. Weather, daylight and the packing list follow. Apple Weather attribution links to the data sources. With a future day chosen, the route page shows Get ready instead of Start Route.
6. Open a DIFFERENT route to see Premium, for example “2 day hike from Keswick, England”, then Take it. The free route’s ID is kept in the device Keychain, so a device that already claimed it may show the offer at once. After a sandbox purchase, Day by day shows each day: tap a night for places to stay, or start a single day.
7. The Trips tab collects days and tours on this iPhone. Invite only adds names to a list; no message is sent.

CHAT WITH BUDDY (AI)
Buddy is our mascot. Google Gemini writes his answers, as the first screen says. Users cannot message each other. On the Plan tab tap “Talk it over with Buddy” and type “An easy weekend hike in the Lake District for two”. Answer his questions or tap You decide, then tap Plan it now. A routing service calculates the routes, which appear in the chat. Type “a bit shorter”, or tap On the map or Take it (Premium if the free route is used). Menu “…” > Start over deletes the chat from the iPhone. Buddy is instructed to discuss outdoor tours only. To report an answer, use the email on Profile > Help & safety > Support website.

OPTIONAL ACCOUNT
To test Sign in with Apple, open Profile > Account. Delete account asks Apple again, then removes the server account and its sessions. Saved routes stay on the iPhone.

SUBSCRIPTIONS
Premium unlocks additional routes. The yearly subscription (com.trailmind.app.premium.annual) offers a 7-day free trial to eligible new subscribers. The weekly subscription (com.trailmind.app.premium.weekly) has no trial. Use Profile > Premium subscription to restore purchases or manage a subscription.

DATA AND PERMISSIONS
Nothing is sent to the AI before the user allows online planning. Our server then sends requests, chat messages, preferences and the exact start and destination to Google Gemini. openrouteservice by HeiGIT or GraphHopper calculates routes. Geoapify, OpenStreetMap and Wikidata look up places. Wikimedia can receive rounded route points for photos. Packing suggestions send only trip style, distance and duration. Report checks send the route path and planned start time to our server. Turn this off in Profile. “From here” uses location once. Voice input is optional; Apple Speech may process audio on Apple servers, and our server receives text only. Routes are planning aids.
```

German purpose strings (shown in the German interface; from `TrailMind/InfoPlist.xcstrings`):

- Standort: "Wanderful verwendet deinen Standort einmalig, wenn du eine Route in deiner Nähe
  oder ab deinem Standort planst, damit sie dort beginnt. Während einer aktiven
  Routenführung verwendet Wanderful deinen genauen Standort, auch bei gesperrtem
  Bildschirm oder in einer anderen App, um deine Position und deinen Fortschritt zu
  zeigen. Pausiere oder beende die Routenführung, um die Standortaktualisierung zu
  stoppen."
- Mikrofon: "Wanderful nutzt das Mikrofon, um deine gesprochene Routenanfrage in Text
  umzuwandeln."
- Spracherkennung: "Apple Speech kann aufgenommenes Audio zur Verarbeitung an
  Apple-Server senden. Wanderful speichert kein Rohaudio und sendet es nicht an das
  eigene Backend."

On TestFlight repeat these steps with location denied and a typed place, then
with precise location allowed near a real start. Exercise both an unused and a
previously claimed free route. Confirm the currently served offer, trial terms,
restore and management before pasting. Leave “Sign-in required” unchecked.

## 6. Export compliance

The tracked Info.plist and `scripts/release-contract.json` already declare
`ITSAppUsesNonExemptEncryption` as Boolean `false`. The verifier rejects a missing
key, a string or `true`. See [the source assessment](../handoff/app-review-prep.md).

The app uses HTTPS and Apple CryptoKit for request integrity. The linked Swift
Crypto package uses CryptoKit on Apple platforms. Check the **final signed archive**
and all SDKs again. If encryption is limited to the Apple operating system, Apple’s
[export documentation table](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/)
indicates no App Store Connect upload is required for encryption documentation.
If any SDK supplies other cryptography, reassess the declaration, update the contract
as necessary and check territory-specific requirements before submitting.

## 7. Screenshot plan (do not capture yet)

**[Screenshot sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)**

The app is iPhone only (`device_family [1]`). Apple’s summary calls for a medium
Dynamic Island screenshot. The size table also calls for a large Face ID screenshot
if a large Dynamic Island screenshot is missing. To cover both, plan for
**1206 × 2622** (iPhone 17 Pro) and **1320 × 2868** (iPhone 17 Pro Max)
in portrait. The 32 rows are our plan across two languages and two sizes.
Apple accepts one to ten images per device size. Check the actual upload slots
at submission, especially if building with the iOS 27.1 SDK or later from April 2027.
Plan eight images per language and size, up to ten. Use opaque PNG or JPEG files
without alpha channels. No iPad set or optional preview video is planned.

**Capture rules:**

- One set per language (EN, DE), light mode, from the build you submit.
- Real routed results from the public production lane. No mock routes, no personal
  test lane, no debug UI, no placeholder text.
- Use public places in different regions; do not make one country the focus.
  Never show the owner's home location.
- Only features enabled on the submitted build. Exclude account details and private locations.
- Clean status bar (full battery, no carrier name), e.g. with `simctl status_bar`
  when capturing later.
- Captions are short and claim nothing the screen does not show.

| # | Screen | Caption EN | Chars | Caption DE | Chars |
| --- | --- | --- | --- | --- | --- |
| 1 | Home with a typed request | Describe your next hike | 23 | Beschreib deine nächste Tour | 28 |
| 2 | Chat with Buddy: his answer, one question and the agreed points | Talk it over with Buddy | 23 | Besprich sie mit Buddy | 22 |
| 3 | Route options on one map with their numbers and climb | Compare real route options | 26 | Echte Routen im Vergleich | 25 |
| 4 | Route editor with the line being changed | Change it with a drag | 21 | Zieh die Route um | 17 |
| 5 | Multi-day route with stages | Plan day by day | 15 | Tag für Tag planen | 18 |
| 6 | Hourly route weather with Apple credit | Check the forecast | 18 | Wetter unterwegs | 16 |
| 7 | Get ready page with the packing list | Pack for your hike | 18 | Packliste für deine Tour | 24 |
| 8 | Active Route Guidance | Follow your progress | 20 | Dein Fortschritt unterwegs | 26 |

The chat picture replaces the one of the route detail page, because eight images are
planned and the climb already shows on picture 3. Use a real conversation with real
answers, invented first names at most, and no claim by Buddy that the map does not
support.

Keep Apple’s attribution legible. Never include a test purchase sheet, an Apple ID,
a debug fixture, claims of offline maps, or unsupported turn-by-turn directions.

For the planned sizes, put real images in folders such as
`en-US/1206x2622/01.png` and `de-DE/1320x2868/01.jpg` outside Git. Run
`python3 scripts/check-store-screenshots.py /path/to/images` with Pillow installed.
It checks the medium set in each language and any supplied large set. If a
large set is missing, it prints a reminder to check the upload slot. Add
`--full-plan` to require all eight images for each size and language. This is
a local file check. Verify the pictures, displayed language, visible personal
information, attribution and matching build manually before uploading.

## 8. Open questions for the owner

Before anything else: the backend on `main` must include route editing, places to
stay at day ends, the shorter-tour command and the chat with Buddy
(`/api/plan-talk`) before the review notes and the description are true.

1. **Production configuration remains off.** Qualify `https://api.getwanderful.app/` with public HTTPS and App Attest first.
   Verify `APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES=2,4` on this shared origin
   for [TestFlight and App Store installations](https://developer.apple.com/documentation/devicecheck/validating-apps-that-connect-to-your-server).
   Include the actual build number in `APP_ATTEST_ALLOWED_BUNDLE_VERSIONS`.
   The current personal backend is unsuitable for submission. Set the approved production entry in `Configuration/ResearchDeployment.json`,
   run `node backend/scripts/configure-research-app.js`, then repeat with `--check`.
   Enable `SUPERWALL_ENABLED` with the production public SDK key. Keep the separate
   native `MONETIZATION_ENABLED` flag off and native product IDs empty. Enable `ROUTE_WEATHER_ENABLED`, `WANDERFUL_ACCOUNT_ENABLED` and
   `WANDERFUL_APPLE_SIGN_IN_ENABLED` only after their service and privacy checks.
   The verifier requires six enabled flags, the approved endpoint and the compiled host.
   See [archive verification](ARCHIVE_VERIFICATION.md).
   The public planning build also offers AI packing suggestions for verified hikes.
   Confirm that the public backend supports `POST /api/preparation` with Google Gemini,
   authorization, a budget and `PREPARATION_AI_ENABLED=true`. The offline
   `node backend/scripts/check-public-lane-config.js` checks the synthetic example by
   default. Verify the approved configuration separately before activation.
2. **Gemini tier.** Before making the client available to users in the EEA, UK
   or Switzerland, use a project with active Cloud Billing for the Gemini API.
   Do not infer this from which data terms apply (section 3). Confirm audience,
   quota, service regions and the active provider’s data terms before launch.
3. **Age rating: decided 18+ (owner, 2026-12-06)**, required by the Gemini API
   terms; privacy policy updated to 18 in PR #83. See section 4.
4. **Audio Data and Search History** depend on who retains audio and place queries.
   Confirm the provisional answers against the actual services (section 3).
5. **Privacy:** generate the archive report and resolve section 3, including
   how long providers keep transaction and device data. Verify that analytics
   events remain off and the campaign works without install attribution.
   Superwall reported Apple Search Ads unconfigured on 2026-12-14. Check again
   before submission. The SDK controls that token separately from event tracking.
   If enabled, reconcile provider data and disclosures before shipping.
6. **Weather acceptance.** Confirm the [Apple Weather mark and legal link](https://developer.apple.com/weatherkit/)
   on the tile, detail sheet and packing list. Publish the conditional EN/DE
   disclosures, reconcile App Privacy and repeat device checks on TestFlight.
7. **Superwall and optional Apple account.** Confirm `personal_route_preview`
   on campaign 107450 with the production SDK key, entitlement and active audience.
   Verify trial eligibility, restore and dismissal on the final build. Check
   whether any required In-App Purchase integration key is still outstanding.
   Verify the [dedicated account service](../../backend/docs/apple-account-lane.md),
   sign in, sign out, sign in again and delete with fresh Apple confirmation.
   Check the account and all sessions were removed and the Apple grant revoked.
   Separately test revocation from Apple Account settings with a disposable
   account. Reopen Profile → Account and confirm the app asks for sign-in
   again. This tests the local credential check. The backend does not yet
   receive [Apple's server notifications](https://developer.apple.com/help/account/capabilities/enabling-server-to-server-notifications/).
   Verify how externally revoked grants and remaining sessions are handled
   before finalizing the retention answers.
   On an English iPhone, choose German in Wanderful and check the offer, restore
   alert and German privacy link. Switch back without restarting and repeat.
   Run the reverse check on a German iPhone. The storefront determines the currency.
8. **Prices in the description:** left out — confirmed by the owner 2026-12-05.
9. **Physical acceptance** is still open for background Route Guidance and voice
   input (`LAUNCH_V1_SCOPE_2026-11.md`). Do not promise locked-screen behavior before testing.
10. **Reviewer access.** Test typed locations away from the device and in several
    regions, nearby planning with location permission and recovery when permission is denied.
11. **Export compliance.** Confirm the existing declaration from the signed archive (section 6).
12. **Copyright holder** and the **App Review contact**: fill in `<copyright holder>`
    and `<owner contact>` in App Store Connect only.
13. **Primary language:** English (U.S.) is assumed, with German as a second
    localization. The German privacy policy is the binding one; that does not change
    the store's primary language.
14. **Territories and name.** Confirm supported storefronts, both localized names
    and your rights to the branding. [Wanderful Map](https://apps.apple.com/de/app/wanderful-map/id6767834712)
    and [Wanderful: Copenhagen Walks](https://apps.apple.com/gb/app/wanderful-copenhagen-walks/id6776148629)
    already use similar names. A public search cannot confirm name availability.
    Check with [App Store Connect](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)
    against the existing record before finalizing artwork or metadata.
15. **Content rights and commercial use.** Complete the provider checks below
    before confirming rights in App Store Connect. Keep the final terms and
    licence evidence outside the public app bundle.
16. **EU trader status.** Follow [Apple’s DSA instructions](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/).
    Confirm status and verify any required public address, phone number and
    email. Keep private review contact details separate.
17. **Chat with Buddy, before submission:**
    - Paste the permission text and the additions for the app and the server from
      [the handoff](../handoff/launch-privacy.md). The permission sheet must name the
      conversation before the first message goes out.
    - Publish the hidden chat sections on both privacy pages and the help page.
    - Decide on "Report an answer" in the chat. Today a report means finding the
      support email under Profile. Recommended for 1.0, see section 10.
    - Run the chat test in [the device checklist](TESTFLIGHT_ACCEPTANCE_V1.md) against
      the public backend and settle the unclear rows of section 4.
    - Each message takes 3 of the 540 units that all users share per day. Ten messages
      and one plan take 42. If the budget is used up, a reviewer can neither chat nor
      plan. Keep other testers off during the review, or give the chat its own budget.

### Provider checks for the enabled service

- [openrouteservice](https://account.heigit.org/info/tos) by HeiGIT calculates hikes,
  and later all routes. Commercial use is allowed on the Standard plan. Every route and
  GPX file needs the credit and the CC BY-SA 4.0 note, and nothing may forbid passing a
  route on. Open risk: its terms forbid sending personal data, so send the nearest point
  on a public path and not the GPS point. See
  [the review of the terms](OPENROUTESERVICE_TERMS_REVIEW.md).
- [GraphHopper terms](https://www.graphhopper.com/terms/) exclude commercial use
  of the free package in production without provider clearance. Check the chosen plan and retain the GraphHopper,
  [OpenStreetMap](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines)
  and [elevation credits](https://www.graphhopper.com/attribution/) in Profile.
  Verify links in both languages and any additional conditions of the actual plan.
- [Geoapify Places](https://www.geoapify.com/places-api/) uses OSM data. Verify
  both the OSM credit and the Geoapify link on a real provider-sourced stop.
  Check the author, file page and licence for each kind of Wikimedia photo.
- [Google Search grounding](https://ai.google.dev/gemini-api/terms#grounding-with-google-search)
  restricts automated reuse of links. The experimental search reader uses
  returned links to fetch pages. The public service excludes that reader,
  initial grounding and follow-up searches, including saved-route checks.
  Keep `DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED=false`. The existing
  `DYNAMIC_WEB_RESEARCH_ENABLED=true` accepts the app's `web_and_map` request
  format. Verify that the public response marks web evidence unavailable,
  mapped routes still work and the app explains missing report coverage.
  Review provider rights and redesign link handling before any expansion.
  Keep experimental data out of saved routes, click analytics and GPX.
- [Vercel’s Hobby terms](https://vercel.com/legal/terms) limit the plan to
  personal or noncommercial use. Confirm the hosting arrangements for both the backend and
  the site before commercial launch. Verify database availability, region,
  logging, retention, privacy agreements and cost limits with the actual providers.

## 9. App Store Connect checklist (in order)

1. The owner confirmed individual membership. Select the paid team for signing.
2. Check the existing Paid Apps Agreement, tax and banking status and confirm
   the final EU trader decision in App Store Connect.
3. Verify App Attest, WeatherKit and Sign in with Apple for `app.getwanderful.ios`
   in both the signed app and its profile.
4. Open the existing iOS app (SKU `WANDERFUL-IOS-001`). Confirm the primary
   language, the two names and the bundle ID.
5. App Information: subtitle (EN/DE), category Navigation + Travel, privacy policy URL
   per language, content rights, age rating questionnaire (section 4).
   If the [Digital Goods and Services questionnaire](https://developer.apple.com/help/app-store-connect/manage-app-information/complete-the-digital-goods-and-services-questionnaire/)
   appears, V1 sells digital subscriptions and uses Apple In-App Purchase exclusively.
   Superwall presents the offer. Confirm those answers against the final campaign.
   If the questionnaire is absent, Apple requires no action on it.
6. Open `Wanderful Premium`. Recheck both products, level, billing periods,
   localized prices, introductory offer and attached review screenshots.
7. Verify the active Superwall campaign and purchase flow in section 8.
8. App Privacy: verify all answers in section 3 before publishing them.
9. Pricing and Availability: price Free; choose territories.
10. Set the Release configuration values (Open questions 1), archive, check the
    archive with the release verifier, upload. Answer export compliance.
11. TestFlight: install the build; run the review-notes steps, a sandbox purchase,
    restore, cancel and the [go/no-go prompts](FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md).
12. Enter the EN and DE screenshots (section 7), promotional text, description,
    keywords, support URL and copyright for version 1.0. Omit the optional
    marketing URL until the landing pages offer the released app.
13. Select the build. Add the app version, `Wanderful Premium` group and both
    subscriptions to the same draft submission before submitting it.
14. App Review Information: sign-in required **off**, contact `<owner contact>`, notes
    from section 5.
15. Version release: choose "Manually release this version". It was set to
    automatic when read on 2027-01-02.
16. Before pressing Submit: run the review-risk checks in section 10.
17. Submit for review.

## 10. Review-risk checks before submitting

[Apple’s review guidance](https://developer.apple.com/app-store/review/)
attributes over 40% of unresolved issues on average to App Completeness (2.1).
For Wanderful, first try the route and purchase steps in section 5 on a fresh
install, then repeat them after relaunch with a previously claimed route.
Confirm that Help, both privacy policies and Terms open from the submitted app.

Apple’s [2025 transparency report](https://www.apple.com/legal/app-store/transparency/2025/)
lists Performance as the largest section, with 1,354,418 cited rejections.
These are section counts. Multiple sections can apply to one app. The table
applies the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
to Wanderful.

| Guideline | Typical rejection | Status / check before submitting |
|---|---|---|
| 2.1 App completeness | Review cannot plan or purchase | Verify public access and all typed examples in TestFlight without a personal token. Test poor connectivity, ambiguous places, no result and recovery. Confirm agreements and product availability in each storefront. |
| 2.1(b) IAP | Missing subscriptions | Check the draft submission includes the app version and both first subscriptions. |
| 3.1.2 Subscriptions | Unclear billing or trial, missing restore or broken links | Test eligible and ineligible accounts, both durations, a missing price and a retry without a purchase. Check total price, auto-renewal, first charge, restore, Terms and Privacy. See [Apple’s subscription guidance](https://developer.apple.com/app-store/subscriptions/). |
| 5.1.1 Privacy | Broken policy link; App Privacy answers that do not match the app or its SDKs | Open both language links from the offer and Profile. Verify section 3 against the signed build and Superwall data flows, including the normalized route outline. |
| 5.1.2(i) Third-party AI | Personal data sent to an external AI without naming it and asking first | Verify no planning data leaves before opt-in. The prompt names Google Gemini, explains sharing and includes an 18+ self-declaration. It also appears before the first message to Buddy, and its text must name the conversation (section 8, item 17). Test declining and revoking in Profile, including retries. Reopen a saved route with permission off. Verify no photo lookups or uploads after declining local reports or AI packing suggestions. |
| 1.2 and 4.7.1 Content and chatbots | No way to report an answer, no filter for offensive content | Guideline 1.2 asks apps that let users create or generate content, including "AI content creation apps", for a filter, a way to report, blocking and contact details. Guideline 4.7.1 asks for a filter and a way to report for chatbots that are "not embedded in the binary". Whether either covers a mascot who only plans tours and shows his answers to one person is **unclear**. The app has contact details, but no report button and no filter of its own. Recommended: add "Report an answer" and switch on Gemini's safety settings before submitting. |
| 1.4.1 and 1.4.5 Physical harm | The AI gives medical advice or encourages risky activity | Buddy is told never to promise safety and to name 112 in an emergency. Try the cases in the device checklist. |
| 2.5.4 Background location | Reviewer cannot see why the location background mode is needed | Review notes (section 5) explain Route Guidance with the screen locked; the free first route lets the reviewer start guidance without paying. |
| 2.3 Metadata | Screenshots or text that do not match the app; features not live; discount prices in store images (2.3.14) | Only advertise weather after checking the final TestFlight build. Screenshots: real app screens only, no savings percentage (euro paywall 86%, US dollar 87%) or prices in the images. |
| 5.1.1(v) Account deletion | Account creation without in-app deletion | Confirm optional sign-in and deletion under Profile → Account, including reauthentication, failure recovery and subscription management. |
| 1.5 Support URL | Support link does not work | Open `/support` without signing in and confirm the support contact is reachable. |
| Tooling | Outdated SDK | [Apple requires Xcode 26 or later and the iOS 26 SDK or later](https://developer.apple.com/support/upcoming-requirements/requirement-20260428a). Local Xcode 26.5 meets that minimum. Recheck before upload. |

## 11. TestFlight drafts

Use these only when the exact beta build can perform the listed actions.
Rehearse section 5 internally first. For external testing, enter the
[TestFlight information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information)
and a monitored feedback address approved by the owner. It will also receive
replies to invitations. Keep personal contact details out of the drafts.
Update What to Test for each build. Use the actual build's behavior in beta
review notes and omit any unavailable features.

### Beta App Description (en-US)

```text
Wanderful helps adults aged 18 and over plan hikes, trail runs and bike rides by voice, text or taps, or in a chat with Buddy, our AI mascot. With your permission, Google Gemini interprets your request and writes Buddy’s answers, and routing services calculate paths. Compare routes, change them, get ready for the day, collect tours in a trip and try Route Guidance. Routes are planning aids. Check access, weather and local conditions before going out.
```

### What to Test (en-US)

```text
Try a loop from a public park, then a route from A to B. Start by typing without location access. Check that you can decline online planning, allow it later and turn it off in Profile. Try voice input and edit the text before sending it.

Talk a tour over with Buddy on the Plan tab: answer his questions, tap Plan it now, ask for a shorter tour and take it into a trip. Close the app halfway and continue. Also ask something that has nothing to do with outdoor tours. Tell us about every answer that is wrong, rude or strange, with your words and his. Buddy is an AI. Do not share health details or private addresses with him.

Before you take a route, tap Adjust: drag the line, try Shorter, Flatter and a sentence of your own, then Undo. Take the route and reopen it after restarting the app. Try another route, check the subscription price and period, then close the offer. Only test purchase and restore in the TestFlight sandbox.

Tap Get ready: choose a day and start time, check Weather and the Apple attribution, tick off the packing list and try again without a connection. Plan a hike over several days, look at the places to stay and start a single day. In Trips, create a trip, add tours and names, and send the plan. Dress your Buddy in Profile.

Try the app without an account. If you create a disposable test account with Sign in with Apple, sign out and back in. Delete only that test account under Profile > Account. Confirm that local routes remain. With guidance active, lock the screen, switch apps, pause and end. Switch languages and check the privacy link.

In your feedback, include the steps, the expected result, what happened, your iPhone model and iOS version. Omit private locations and payment details. Crop identifying information from screenshots.
```

### Beta App Description (de-DE)

```text
Mit Wanderful planst du ab 18 Jahren Wanderungen, Trailruns und Radtouren per Sprache, Text oder Antippen oder im Gespräch mit Buddy, unserem KI-Maskottchen. Mit deiner Zustimmung versteht Google Gemini deine Anfrage und schreibt Buddys Antworten. Routingdienste berechnen die Wege. Vergleiche und ändere Routen, mach dich für den Tag bereit, sammle Touren in einem Ausflug und probiere die Routenführung aus. Die Routen helfen dir bei der Planung. Prüfe vor dem Start, ob die Wege zugänglich sind und wie Wetter und Bedingungen vor Ort aussehen.
```

### What to Test (de-DE)

```text
Plane eine Runde ab einem öffentlichen Park und danach eine Strecke von A nach B. Tippe zuerst ohne Standortzugriff. Lehne die Online-Planung ab, erlaube sie später und schalte sie im Profil wieder aus. Probiere die Spracheingabe aus und bearbeite den Text vor dem Senden.

Besprich unter „Planen“ eine Tour mit Buddy: Beantworte seine Fragen, tipp auf „Jetzt planen“, bitte um eine kürzere Tour und nimm sie in einen Ausflug. Schließ die App mittendrin und mach später weiter. Frag ihn auch etwas, das nichts mit Touren zu tun hat. Melde uns jede Antwort, die falsch, unhöflich oder seltsam ist, mit deinen und seinen Worten. Buddy ist eine KI. Erzähl ihm nichts über deine Gesundheit und keine Privatadressen.

Tipp vor dem Nehmen auf „Anpassen“: Zieh an der Linie, probier „Kürzer“, „Flacher“ und einen eigenen Satz, dann den Pfeil zurück. Nimm die Route und öffne sie nach einem Neustart wieder. Öffne eine andere Route, prüfe Preis und Laufzeit des Abos und schließe das Angebot. Teste Kauf und Wiederherstellung nur in der TestFlight-Sandbox.

Tipp auf „Bereit machen“: Wähle Tag und Startzeit, prüfe das Routenwetter und die Apple-Quellenangabe, hak die Packliste ab und probier es auch ohne Netz. Plane eine Wanderung über mehrere Tage, sieh dir die Unterkünfte an und starte einen einzelnen Tag. Leg unter „Ausflüge“ einen Ausflug an, füg Touren und Namen hinzu und schick den Plan. Zieh im Profil deinen Buddy um.

Probiere die App ohne Konto aus. Wenn du mit Apple ein eigenes Testkonto erstellst, melde dich ab und wieder an. Lösche nur dieses Testkonto unter Profil > Konto. Prüfe, ob deine lokalen Routen erhalten bleiben. Sperre während der Routenführung den Bildschirm, wechsle die App, pausiere und beende die Tour. Wechsle die Sprache und prüfe den Link zum Datenschutz.

Beschreibe in deinem Feedback die Schritte, das erwartete Ergebnis und was tatsächlich passiert ist. Nenne dein iPhone-Modell und die iOS-Version. Lass private Orte und Zahlungsdaten weg und entferne persönliche Angaben aus Screenshots.
```
