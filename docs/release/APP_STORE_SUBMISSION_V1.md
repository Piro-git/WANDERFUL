# App Store submission pack — Wanderful V1

Status: **ready-to-paste draft for owner review. Nothing has been entered in App Store
Connect.** Written 2026-12-05 against `main` @ `876927d`.

This file replaces these older drafts (they stay in the repository as history):
`APP_STORE_METADATA_AND_TRACEABILITY.md`, `STORE_COPY_2026-09-15.md`,
`APP_PRIVACY_DRAFT.md`, `APP_REVIEW_NOTES.md`, `SCREENSHOT_PLAN.md`,
`PRIVACY_MANIFEST_DECISION.md` and the November listing
`app-store-v1/STORE_LISTING_V1_2026-11.md`. Scope comes from
`LAUNCH_V1_SCOPE_2026-11.md`.

Rules for using this pack:

- The code is the authority. Every claim below was checked against the source on the
  date above. Re-check a claim if the feature changed before you submit.
- Use only text for features that are **on in the submitted build**. Route weather
  is off at launch (`ROUTE_WEATHER_ENABLED = false`), so nothing here offers weather as a feature.
- Do not claim worldwide coverage, verified safety, water, legal camping or scenic
  quality. Routes are planning aids.
- Do not put a personal name or email into App Store Connect fields that this pack
  marks with `<owner contact>` or `<copyright holder>` without deciding it first.

## 0. What V1 is, as found in the code

| Fact | Where it is in the code | Status |
| --- | --- | --- |
| Display name "Wanderful", bundle `com.trailmind.app`, version 1.0 (1), iPhone only, portrait, iOS 26.0+ | `Configuration/Production.xcconfig`, `scripts/release-contract.json` | Confirmed |
| Hike, trail run and bike planning; loop, A→B and multi-day route types | `TrailMind/Views/Home/HomeView.swift` (`kinds: [.loop, .pointToPoint, .multiDay]`), "Day by day" in `TrailMind/Views/Route/RouteDetailView.swift` | Confirmed |
| Typed or spoken request goes to the Wanderful backend; Gemini reads it; GraphHopper calculates the path | `TrailMind/Services/OnlinePlanningConsent.swift` (consent copy names Google Gemini, research services, GraphHopper) | Confirmed in source; needs `PRODUCTION_RESEARCH_ENABLED` and a backend URL in Release (see Open questions) |
| One-time consent before the first online request | `OnlinePlanningConsent` + `OnlinePlanningConsentCard` in `TrailMind/Views/Home/PlanningComposerParts.swift` | Confirmed |
| Voice input with Apple Speech (`SFSpeechRecognizer`, server recognition allowed; on-device is **not** forced) | `TrailMind/Services/VoicePlanningService.swift` (`AppleVoiceRecognitionManager`) | Confirmed |
| Route Guidance with background location, When-In-Use only (no Always) | `UIBackgroundModes = location` and only `NSLocationWhenInUseUsageDescription` in `Configuration/TrailMind-Info.plist` | Confirmed in source; no physical acceptance yet |
| "Near me / from here" planning uses the device location once | `HomeView.swift` (`.nearMe` → `CoreLocationCurrentLocationService`) | Confirmed |
| No accounts: Sign in with Apple and the Account screen are hidden unless `WANDERFUL_ACCOUNT_ENABLED` and `WANDERFUL_APPLE_SIGN_IN_ENABLED` are on; both are `false` | `TrailMind/Services/AccountAccess.swift`, `TrailMind/Views/Onboarding/OnboardingView.swift:233`, `Configuration/Shared.xcconfig` | Confirmed. So in-app account deletion is not required. |
| Paywall through Superwall placement `personal_route_preview`; first route free incl. Route Guidance, remembered in the Keychain | `TrailMind/Services/RouteAccessGate.swift`, `TrailMind/Services/FreeRouteClaimStore.swift` | Confirmed |
| Restore purchases and Manage subscription outside the paywall | Profile → "Premium subscription" (`SuperwallSubscriptionControlsView` in `TrailMind/Views/Premium/PremiumPaywallView.swift`, used in `TrailMind/Views/Profile/ProfilePreferencesView.swift:106`) | Confirmed |
| Terms of Use = Apple standard EULA; privacy link by language (EN `/privacy`, DE `/datenschutz`); support `/support` | `Configuration/Shared.xcconfig` (`PRODUCTION_*_URL`), `scripts/release-contract.json` | Confirmed |
| Privacy policy pages exist | `wanderful-landing-trail-buddy/site/privacy.html`, `datenschutz.html`, `support.html`, `impressum.html` (`cleanUrls` on) | Confirmed in the repository. Check the live site before submitting. |
| Personal test lane (`PERSONAL_TEST_*`) | Must not ship; reviewers use the public lane | Owner rule (`LAUNCH_V1_SCOPE_2026-11.md`) |

## 1. Store listing text

Limits (App Store Connect): name 30, subtitle 30, promotional text 170, keywords 100,
description 4,000 characters. Counts below were made by script. Keyword counts show
characters and UTF-8 bytes (umlauts are 2 bytes); both are under 100.

Keywords do not repeat words that are already in the name or subtitle (Apple indexes
those anyway). No competitor names.

### English (primary language: English (U.S.))

| Field | Text | Count |
| --- | --- | --- |
| Name | `Wanderful: AI Route Planner` | 27 / 30 |
| Subtitle | `Hikes, runs & rides by voice` | 28 / 30 |
| Promotional text | `Say or type the hike, trail run or bike ride you have in mind. Wanderful plans real route options on mapped paths, so you can compare them and head out.` | 152 / 170 |
| Keywords | `hiking,trail,loop,trailrun,bike,cycling,walk,gpx,outdoor,elevation,map,navigation,trek,multiday` | 95 / 100 |
| What's New | `First release. Describe a hike, trail run or bike ride by voice or text, compare real route options and follow your route with Route Guidance. Your first route is free.` | 168 / 4,000 |

Description — 2,159 / 4,000 characters:

```text
Describe the outdoor day you have in mind, by voice or text. Wanderful reads your request with AI and builds real route options on mapped paths, with distance, estimated time and elevation you can compare before you go.

PLAN FROM AN IDEA
• Hikes, trail runs and bike rides, as a loop or from A to B
• Multi-day trips, laid out day by day
• Say it the way you would tell a friend: distance, time, start point and what you would like to see
• Start from where you are or from a place you name
• Add a Trail Profile with your usual preferences, or plan without one

COMPARE REAL ROUTES
• Each option on the map, with distance, estimated time and elevation
• Why an option fits your request, kept apart from the measured route facts
• Wishes like views or quiet paths are shown as wishes unless map data confirms them
• Photos of places along the way from Wikimedia Commons
• A packing list that follows the route

ON THE WAY
• Route Guidance shows your position and progress, also with the screen locked
• Save routes on your iPhone or share them as GPX files

PLAN WITH CARE
Routes are planning aids. They do not guarantee safety, access, scenery or water. AI and source information can be incomplete or wrong. Check signs, weather, trail conditions, closures and local rules before you start. Planning needs an internet connection. Coverage depends on the map and place data available for an area.

WANDERFUL PREMIUM
Your first route is free, including Route Guidance. From your second route on, opening a route needs Wanderful Premium, an auto-renewing subscription. Choose yearly, with a 7-day free trial for eligible new subscribers, or weekly. The price for your country is shown before you buy. Payment is charged to your Apple Account when you confirm the purchase. The subscription renews automatically unless you cancel it at least 24 hours before the end of the current period. If you cancel during the free trial at least 24 hours before it ends, you are not charged. Manage or cancel it in your Apple Account settings.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://getwanderful.app/privacy
```

### German (Deutsch)

| Feld | Text | Anzahl |
| --- | --- | --- |
| Name | `Wanderful: KI-Routenplaner` | 26 / 30 |
| Untertitel | `Wandern, Laufen, Radeln` | 23 / 30 |
| Werbetext | `Sag oder schreib, welche Wanderung, welchen Lauf oder welche Radtour du dir vorstellst. Wanderful plant echte Routen auf kartierten Wegen zum Vergleichen.` | 154 / 170 |
| Keywords | `wanderung,rundwanderung,trailrunning,fahrrad,radtour,wanderweg,gpx,outdoor,höhenmeter,mehrtägig` | 95 Zeichen / 97 Bytes |
| Neuerungen | `Erste Version. Beschreib eine Wanderung, einen Lauf oder eine Radtour per Sprache oder Text, vergleiche echte Routen und folge der Routenführung. Deine erste Route ist kostenlos.` | 178 / 4.000 |

Beschreibung — 2.385 / 4.000 Zeichen:

```text
Beschreib deinen Tag draußen, per Sprache oder Text. Wanderful versteht deinen Wunsch mit KI und baut echte Routen auf kartierten Wegen, mit Länge, geschätzter Zeit und Höhenmetern, die du vor dem Start vergleichen kannst.

AUS EINER IDEE PLANEN
• Wanderungen, Trailruns und Radtouren, als Runde oder von A nach B
• Mehrtägige Touren, Tag für Tag aufgeteilt
• Sag es so, wie du es jemandem erzählen würdest: Länge, Zeit, Startpunkt und was du sehen möchtest
• Starte dort, wo du bist, oder an einem Ort deiner Wahl
• Mit einem Trail-Profil für deine üblichen Vorlieben oder ganz ohne

ECHTE ROUTEN VERGLEICHEN
• Jede Option auf der Karte, mit Länge, geschätzter Zeit und Höhenmetern
• Warum eine Option zu deinem Wunsch passt, getrennt von den gemessenen Routendaten
• Wünsche wie Aussicht oder ruhige Wege bleiben Wünsche, bis Kartendaten sie bestätigen
• Fotos von Orten entlang der Strecke von Wikimedia Commons
• Eine Packliste, die zur Route passt

UNTERWEGS
• Die Routenführung zeigt deine Position und deinen Fortschritt, auch bei gesperrtem Bildschirm
• Routen auf dem iPhone speichern oder als GPX-Datei teilen

MIT BEDACHT PLANEN
Routen sind eine Planungshilfe. Sie garantieren keine Sicherheit, keinen Zugang, keine Aussicht und kein Wasser. KI und Quellen können unvollständig oder falsch sein. Prüfe vor dem Start Beschilderung, Wetter, Wegzustand, Sperrungen und lokale Regeln. Die Planung braucht eine Internetverbindung. Die Abdeckung hängt von den Karten- und Ortsdaten ab, die für eine Gegend verfügbar sind.

WANDERFUL PREMIUM
Deine erste Route ist kostenlos, einschließlich Routenführung. Ab der zweiten Route brauchst du zum Öffnen einer Route Wanderful Premium, ein sich automatisch verlängerndes Abo. Wähle jährlich, mit 7 Tagen kostenlosem Test für berechtigte neue Abonnenten, oder wöchentlich. Den Preis für dein Land siehst du vor dem Kauf. Die Zahlung wird bei Bestätigung des Kaufs über deinen Apple Account abgerechnet. Das Abo verlängert sich automatisch, wenn du es nicht mindestens 24 Stunden vor Ende des laufenden Zeitraums kündigst. Wenn du im kostenlosen Test mindestens 24 Stunden vor dessen Ende kündigst, zahlst du nichts. Verwalten und kündigen kannst du das Abo in den Einstellungen deines Apple Accounts.

Nutzungsbedingungen: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://getwanderful.app/datenschutz
```

### Notes on the text

- **What's New:** App Store Connect does not show this field for an app's first
  version. Keep the text for the in-app or marketing use, or for 1.0.1.
- **Prices are not written in the description.** The German description also serves
  Austria and Switzerland (CHF), so a fixed "USD 39.99" would be wrong in some
  storefronts. The price, period and trial appear in the paywall and Apple's purchase
  sheet. The earlier November draft had fixed prices; the owner confirmed leaving
  them out on 2026-12-05.
- Every bullet was checked against the code: multi-day "Day by day"
  (`RouteDetailView.swift`), Trail Profile (`HikingPreferenceProfileStore.swift`),
  Wikimedia Commons photos (`WikimediaCommonsPhotoResolver.swift`), packing list
  (`TrailMind/Views/Preparation/HikePreparationView.swift`), GPX (`GPXExporter.swift`),
  wishes shown as wishes (`PlanningViews.swift:943`, `HikingProfileViews.swift:124`),
  background guidance (`UIBackgroundModes`). "Also with the screen locked" still needs
  the physical-device acceptance listed in `LAUNCH_V1_SCOPE_2026-11.md`.
- Once route weather is on in a later build, add under COMPARE REAL ROUTES:
  EN `• Hour-by-hour weather along the route for your start time, with sunset` /
  DE `• Wetter Stunde für Stunde entlang der Route zu deiner Startzeit, mit Sonnenuntergang`.

### URLs

| Field | English | German |
| --- | --- | --- |
| Support URL (required) | `https://getwanderful.app/support` | `https://getwanderful.app/support` (page is English; it says German questions are welcome) |
| Marketing URL (optional) | `https://getwanderful.app` | `https://getwanderful.app/de` (`site/de.html`, clean URLs on) |
| Privacy Policy URL (per localization) | `https://getwanderful.app/privacy` | `https://getwanderful.app/datenschutz` |
| Terms of Use (EULA) | Apple standard EULA — leave the custom EULA field empty in App Store Connect | same |
| Copyright | `2026 <copyright holder>` | same |

Open each URL in a private browser window before submitting. All four pages exist in
`wanderful-landing-trail-buddy/site/`; this pack did not check the live site.

## 2. Category

| | Recommendation | Why |
| --- | --- | --- |
| Primary | **Navigation** | Matches `LSApplicationCategoryType = public.app-category.navigation` in `Info.plist` and the release contract. Route planning and guidance is the core. |
| Secondary | **Travel** | Trip and day-out planning. |
| Alternative secondary | Health & Fitness | Many outdoor apps use it. It can suggest workout tracking, which V1 does not do. Owner choice. |

## 3. App Privacy ("nutrition label")

### How the app handles data (from the code)

| Flow | What leaves the device | Recipient | Source |
| --- | --- | --- | --- |
| Online route planning | Request text (typed or transcribed), start/destination place names or coordinates, activity, length, Trail Profile preferences | Wanderful backend (Vercel, Frankfurt) → Google Gemini, research services (Geoapify, Overpass/OSM, Wikidata/Wikimedia), GraphHopper | `OnlinePlanningConsent.swift`, `DynamicResearchPlanningClient.swift`, `BackendRouteGateway.swift`; privacy policy §6 |
| "Near me / from here" | Device location once, as the start point | Wanderful backend; Apple reverse geocoding for the place name | `HomeView.swift` `.nearMe`, `CurrentLocationResolution.swift`; privacy policy §6 "Location" |
| Route Guidance | Nothing. Positions stay on the device. | — | Privacy policy §6 "Location"; `RouteGuidanceView.swift` |
| Voice input | Audio to Apple Speech (may be processed on Apple servers). Not sent to the Wanderful backend. | Apple | `VoicePlanningService.swift` (no `requiresOnDeviceRecognition`); `NSSpeechRecognitionUsageDescription` |
| Abuse protection | App Attest key ID and attestation; the backend stores an installation record with hashed identifiers (deleted after 12 months unused) and a short-lived hash of the connection address | Wanderful backend, Apple App Attest | `AppAttestService.swift`, `SecureInstallationStore.swift`; `DATA_FLOW_RETENTION_AND_DELETION.md` |
| Paywall and subscriptions | Superwall user ID (random alias), vendor ID (IDFV), device info (model, OS, language, region), paywall events, purchase/transaction info, an Apple AdServices attribution token; on route open: `route_type`, `distance_km`, `free_route_used` | Superwall | `RouteAccessGate.swift:173`; SuperwallKit 4.16.1 `DeviceHelper.swift` (IDFV), `AttributionFetcher.swift` (`idfv`, AdServices); privacy policy §6 "Subscription" |
| Photos and search-suggestion images | The device's IP address when images load | Wikimedia, Google (direct from the app) | `WikimediaCommonsPhotoResolver.swift`, `DynamicWebResearchView.swift` (`GroundedSearchSuggestions`) |
| Backend metrics | Counts and categories only. `provider_call_usage` has provider, phase, call, outcome and token/search counts; no prompt, no coordinates. | Server logs | `backend/src/operations/operationalEvents.js`, `backend/src/llmPlanning/adapters/interactionMetrics.js` (`safeProviderUsageEvent`) |
| Not in V1 | Supabase profile sync (`SUPABASE_ONBOARDING_SYNC_ENABLED = false`), accounts, analytics or crash SDKs, ads, IDFA / App Tracking Transparency (no `AdSupport` or `ATTrackingManager` anywhere) | — | `Configuration/Shared.xcconfig`, `scripts/release-contract.json` |

### Answers

"Linked" follows Apple's definition: data tied to a persistent identifier (such as the
Superwall user ID or vendor ID) counts as linked even without an account.

**Tracking: No** for every type. No IDFA, no data broker, no ad networks. The privacy
manifest says `NSPrivacyTracking = false` (`TrailMind/PrivacyInfo.xcprivacy`), and so
does SuperwallKit's own manifest. The AdServices token is Apple's attribution API and
does not need App Tracking Transparency.

| Apple data type | Collected | Linked | Tracking | Purposes | Reason / source |
| --- | --- | --- | --- | --- | --- |
| Contact Info (name, email, phone, address, other) | No | — | — | — | No account, no in-app form. Support email happens outside the app. |
| Health & Fitness | No | — | — | — | No HealthKit, no workout recording. Guidance positions stay on the device. |
| Financial Info | No | — | — | — | Apple handles payment. |
| **Location — Precise** | **Yes** | No | No | App Functionality | "Near me" sends the device location as the start point (`HomeView.swift` `.nearMe`). The backend logs keep no exact coordinates (privacy policy §6). |
| Location — Coarse | No | — | — | — | Precise covers it. The IP hash is only for rate limits, not location. |
| Sensitive Info | No | — | — | — | |
| Contacts | No | — | — | — | |
| User Content — Emails or Text Messages | No | — | — | — | |
| User Content — Photos or Videos | No | — | — | — | Photos are loaded from Wikimedia, not collected. |
| **User Content — Audio Data** | **Owner decision; recommend Yes** | No | No | App Functionality | Apple Speech may send audio to Apple servers; the purpose string says so. The audio never reaches Wanderful's backend. A strict reading of "collect" excludes Apple's own processing; `LAUNCH_V1_SCOPE_2026-11.md` asks App Privacy to cover it. Declaring it costs little and matches the permission text. |
| User Content — Gameplay Content | No | — | — | — | |
| User Content — Customer Support | No | — | — | — | No in-app support channel. |
| **User Content — Other User Content** | **Yes** | No | No | App Functionality (see Gemini note) | Route request text and Trail Profile preferences sent to the backend and Gemini (`OnlinePlanningConsent.swift`). No identifier goes with it to Google (privacy policy §6). |
| Browsing History | No | — | — | — | |
| Search History | No (owner may choose Yes) | — | — | — | The route request is declared as Other User Content. A route request can also be read as an in-app search; declaring it in both places is the cautious choice. |
| **Identifiers — User ID** | **Yes** | Yes | No | App Functionality, Analytics | Superwall assigns a random app user ID (alias). No `identify` call in the app. |
| **Identifiers — Device ID** | **Yes** | Yes | No | App Functionality, (Analytics for Superwall) | App Attest installation record (declared in `PrivacyInfo.xcprivacy` as `DeviceID`, linked, App Functionality); Superwall sends IDFV. |
| **Purchases — Purchase History** | **Yes** | Yes | No | App Functionality, Analytics | Superwall checks entitlements and records purchases. SuperwallKit's manifest declares Purchase History (not linked); with its user ID and IDFV, "linked" is the safer answer. |
| **Usage Data — Product Interaction** | **Yes** | Yes | No | App Functionality, Analytics | Superwall paywall events and the placement parameters `route_type`, `distance_km`, `free_route_used`. |
| Usage Data — Advertising Data | No | — | — | — | |
| Usage Data — Other Usage Data | No | — | — | — | |
| Diagnostics — Crash Data | No | — | — | — | No crash SDK. Apple's own opt-in crash reports are not declared by apps. |
| Diagnostics — Performance Data | No | — | — | — | Backend latency logs are not tied to a user or device. |
| Diagnostics — Other Diagnostic Data | No (verify Superwall) | — | — | — | Superwall receives device model and OS version. Superwall's App Privacy guidance decides whether this is declared here; check it. |
| Surroundings, Body | No | — | — | — | |
| Other Data Types | No | — | — | — | |

**Gemini note.** The live privacy policy says the backend uses the **free** Gemini API
tier, under which Google may use the content to improve its products. If that stays,
add "Other Purposes" to Other User Content (and Precise Location if coordinates reach
Gemini). The scope document plans a paid tier for EEA/UK/CH users; decide before
submitting (Open questions 2).

**Privacy manifest.** `TrailMind/PrivacyInfo.xcprivacy` declares only `DeviceID` plus
two required-reason APIs (file timestamp `C617.1`, UserDefaults `CA92.1`).
SuperwallKit adds Purchase History. App Store Connect's privacy report builds from
these manifests, so the report will show less than the label above. Apple does not
require them to be equal, but they should not contradict each other. Adding Precise
Location, Other User Content and (if chosen) Audio Data to the app's manifest is a
small code change; `scripts/release-contract.json` pins the manifest content and must
change with it (Open questions 5). Generate the privacy report from the signed archive
(Xcode Organizer → Generate Privacy Report) and compare it with this table.

## 4. Age rating

Apple's questionnaire (updated in 2025, with ratings 4+, 9+, 13+, 16+, 18+). The
exact wording of each question must be read in App Store Connect; answers below are
from the code.

| Question area | Answer | Why |
| --- | --- | --- |
| Parental controls / age assurance (in-app controls) | No | None in the app. |
| Unrestricted web access | **No** | The only web view shows Google search suggestions in a locked `WKWebView`: JavaScript off, strict content policy, no navigation; a tapped link opens in Safari (`DynamicWebResearchView.swift:86-120`). Source links also open outside the app. |
| User-generated content | No | No sharing between users. GPX goes out through the system share sheet. |
| Messaging and chat | No | No chat between people. The AI is not an open chat. |
| Advertising | No | |
| Profanity, horror, alcohol/tobacco/drugs, sexual content, violence, weapons | None | |
| Gambling, contests, loot boxes | None | |
| Medical or treatment information | None | |
| Health or wellness topics | None (verify wording) | Route planning, not health advice. If Apple's definition includes fitness activity, choose "Infrequent". |
| AI-generated content (if asked) | Yes | Route descriptions, "why it fits" text, packing suggestions ("AI-selected option") and research notes are AI-written. Answer honestly if the form asks. |

With these answers, the computed rating is most likely **4+**.

**4+ or 16+ — owner decision.** The facts on each side:

- For **4+** (the computed result): no objectionable content, no unrestricted web,
  no user content, no chat. A higher rating hides the app from children's accounts
  and Family Sharing limits, so it reaches fewer people.
- For **16+** (manual higher rating, if App Store Connect offers it):
  - The live privacy policy (§9) says the app is meant for people aged **16 and
    over**. A 4+ rating contradicts that.
  - Under GDPR Art. 8 and German law, consent from a child under 16 needs a parent.
    The app asks for consent before sending requests to Google Gemini.
  - Google's Gemini API terms have had an age clause for apps used by people under
    18. **Check the current terms.** If the clause applies, even 18+ may be the
    right answer, or the provider terms must change.
  - Outdoor routes carry physical risk. This is not a rating question, but a higher
    rating fits the "plan with care" message.

**Decided (owner, 2026-12-06): 18+.** Google's Gemini API terms (effective
2026-03-23, "Age Requirements") forbid API clients "directed towards or likely to be
accessed by individuals under the age of 18". The privacy policy's minimum age moves
from 16 to 18 to match (PR #83). In App Store Connect, set the age rating manually to
18+ (the questionnaire alone would compute 4+). Revisit only if planning moves to a
Gemini offer whose terms allow younger users.

## 5. App Review notes (English, paste into "Notes")

Length: 3,590 / 4,000 characters (App Store Connect limit for review notes).

```text
Wanderful plans hikes, trail runs and bike rides. You describe the route by text or voice. Our backend uses Google Gemini to read the request; GraphHopper calculates the real path. Routes are planning aids.

NO ACCOUNT NEEDED
There is no sign-in and no account in this version.

HOW TO TEST
1. Complete the short onboarding (choices can be skipped).
2. On Home, type or speak a request. Before the first online request the app asks once for permission to send it to our backend, Google Gemini, research services and GraphHopper. Tap "Allow & build route".
3. Wait for route options (usually under a minute).
4. Open one route. This FIRST route is free, including Route Guidance. A hint above the cards says so.
5. In the route, tap Start Route to try Route Guidance.
6. Go back and open a DIFFERENT route (another card, or plan a new request). From this second route on, the Wanderful Premium paywall appears.

SUBSCRIPTIONS
- com.trailmind.app.premium.annual: yearly, with a 7-day free trial for eligible new subscribers.
- com.trailmind.app.premium.weekly: weekly.
Purchases use the App Review sandbox. Restore purchases and Manage subscription are in Profile > Premium subscription. Terms of Use (Apple standard EULA) and the Privacy Policy are linked on the paywall and in Profile > Help & legal.
Note: the free route is remembered in the device Keychain. If this device already opened a free route, the paywall appears on the first route you open.

SAMPLE PROMPTS (work from wherever you are; allow location for the "near me" ones)
- A 10 km loop hike near me
- A 1-hour trail run loop from here
- A 25 km bike ride near me, mostly flat
- A 2-day hike starting near me
- Hike from <a town near you> to <another town near you>
Without location, name a start place, e.g. "A 10 km loop hike from <a town near you>". If no route can be planned, the app says so instead of inventing one.

WHY WE ASK FOR PERMISSIONS
- Location (When In Use): once to start a route "near me" or "from here", and continuously only while Route Guidance runs, also with the screen locked. That is why the app has the location background mode. It never asks for Always.
  Purpose string: "Wanderful uses your location once when you plan a route near you or from where you are, to start the route there. During active Route Guidance it uses your precise location, including when the screen is locked or you use another app, to show your position and progress. Pause or end guidance to stop location updates."
- Microphone: only when you tap the microphone.
  Purpose string: "Wanderful uses the microphone to turn your spoken route request into text."
- Speech Recognition: Apple Speech turns the recording into text.
  Purpose string: "Apple Speech can send captured audio to Apple's servers for processing. Wanderful does not retain raw audio or send it to its own backend."
The German interface shows them in German.

SAFETY AND AI DISCLOSURE
- Route detail, "Before you go": "Routes are planning aids. Check weather, local rules, trail conditions and water availability." plus route-specific safety notes.
- Profile > Help & legal > Help & safety: "Route Guidance is a planning aid, not a safety guarantee. Check signs, weather, trail conditions, closures, local rules and water availability."
- Onboarding: "AI-assisted route. Review the mapped route before starting." and "Requested features are preferences, not verified guarantees."
- AI suggestions are labelled, e.g. "AI-selected option" in the packing list. The permission screen names Google Gemini before any request is sent.

CONTACT
<owner contact>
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

Before pasting the notes, confirm in a TestFlight build: the onboarding steps, that the
first-route hint shows, that a second route shows the paywall, and that the sample
prompts work from a US location (Apple's reviewers are often there). Also set "Sign-in
required" to **off** in App Review Information.

## 6. Export compliance

**Answer:** the app uses encryption, and only encryption that is exempt. No
documentation upload is expected.

Reasoning from the code:

- Network traffic is HTTPS through Apple's `URLSession` (and the Superwall SDK's own
  HTTPS calls).
- `CryptoKit` is used for SHA-256 hashing and P-256 signatures (App Attest request
  binding; the personal test lane's signer, which does not ship). That is
  authentication and integrity, not confidentiality.
- No custom or proprietary encryption algorithm, no VPN, no end-to-end messaging.
- The Supabase package is linked (sync is off) and pulls in `swift-crypto`. On Apple
  platforms it forwards to CryptoKit. Confirm in the archive that no other encryption
  library is linked.

In App Store Connect: "Does your app use encryption?" → Yes. For the type, choose
the option for encryption that is only in Apple's operating system or exempt
(HTTPS, authentication). Read the current wording; Apple has changed it before.

`ITSAppUsesNonExemptEncryption` is **not set** in `Configuration/TrailMind-Info.plist`
today, so App Store Connect asks for every build. After confirming the answer from the
signed archive, set it to `NO` in a separate code change (and in
`scripts/release-contract.json`). Earlier decision: `da4bbe2` "Leave export compliance
to the signed-archive assessment".

France: the exempt path needs no French declaration. Re-check if a non-Apple crypto
library turns up in the archive.

## 7. Screenshot plan (do not capture yet)

**Sizes (verify in App Store Connect):** the app is iPhone only (`device_family [1]`),
so no iPad set. Apple currently requires a **6.9-inch** iPhone set (1320 × 2868
portrait; 1290 × 2796 is also accepted). If no 6.9-inch set is given, a 6.5-inch set
(1284 × 2778 or 1242 × 2688) is required instead. Smaller iPhones use scaled versions.
Up to 10 screenshots per language; we plan 6. App preview video: optional, not planned.

**Capture rules:**

- One set per language (EN, DE), light mode, from the build you submit.
- Real routed results from the public production lane. No mock routes, no personal
  test lane, no debug UI, no placeholder text.
- Use public places in different regions; do not make one country the focus.
  Never show the owner's home location.
- Only features that are on in the submitted build. No weather. No account screen.
- Clean status bar (full battery, no carrier name), e.g. with `simctl status_bar`
  when capturing later.
- Captions are short and claim nothing the screen does not show.

| # | Screen | Caption EN | Chars | Caption DE | Chars |
| --- | --- | --- | --- | --- | --- |
| 1 | Home with a request typed or being spoken | Plan it by voice or text | 24 | Per Sprache oder Text planen | 28 |
| 2 | Route options with map thumbnails, distance, time, elevation | Compare real route options | 26 | Echte Routen im Vergleich | 25 |
| 3 | Route detail: map, stats and "why it fits" | Why each route fits your wish | 29 | Warum die Route zu dir passt | 28 |
| 4 | Multi-day route, "Day by day" section | Day by day for multi-day trips | 30 | Mehrtägig, Tag für Tag geplant | 30 |
| 5 | Packing list for the route | A packing list for your route | 29 | Packliste passend zur Route | 27 |
| 6 | Route Guidance with position and progress | See your progress on the trail | 30 | Dein Fortschritt auf dem Weg | 28 |

Not in screenshots: the paywall (not needed), weather (off), Sign in with Apple
(off), turn-by-turn or offline-map wording (not offered).

## 8. Open questions for the owner

1. **Release configuration is not switched on yet.** On `main`, `Shared.xcconfig`,
   `ResearchDeployment.xcconfig` and `release-contract.json` keep
   `SUPERWALL_ENABLED`, `RESEARCH_GUIDED_PLANNING_ENABLED`, `REMOTE_INTENT_ENABLED`
   false and the backend URL, Superwall key and product IDs empty. A Release build
   from `main` today cannot plan a route or show the paywall. Everything in this
   pack assumes those values are set before the archive.
2. **Gemini tier.** The Gemini API terms allow only Paid Services for apps offered
   to users in the EEA, Switzerland and the UK, so the paid tier is required before
   launch. The live privacy policy says "free tier" and that Google may use
   the content to improve its products. The scope document plans a paid tier for
   EEA/UK/CH. This changes the App Privacy purposes (section 3) and the privacy
   policy text. Also check the Gemini terms' age clause (section 4).
3. **Age rating: decided 18+ (owner, 2026-12-06)**, required by the Gemini API
   terms; privacy policy updated to 18 in PR #83. See section 4.
4. **Audio Data and Search History** in App Privacy: declare or not (section 3).
   Recommendation: declare Audio Data; Search History is optional.
5. **Privacy manifest:** add Precise Location, Other User Content (and Audio Data if
   declared) to `PrivacyInfo.xcprivacy` and the release contract, so the privacy
   report matches the label. Code change, separate PR.
6. **Profile shows "Account sign-in is not available in this build."**
   (`ProfilePreferencesView.swift:94`). App Review may read this as an unfinished
   feature (Guideline 2.1). Suggest hiding the whole Account section while accounts
   are off. Code change, separate PR.
7. **Superwall dashboard:** publish the paywalls, enable `personal_route_preview` and
   its audience, connect App Store Connect. Checked 2026-12-05: no campaign uses the
   `onboarding_start` placement (`SuperwallOnboardingClient.swift`), so no paywall
   shows before the free first route. Keep it that way. The paywall must show price, period, trial terms,
   and the EULA and privacy links (Guideline 3.1.2).
8. **Prices in the description:** left out — confirmed by the owner 2026-12-05.
9. **Physical acceptance** is still open for background Route Guidance and voice
   input (`LAUNCH_V1_SCOPE_2026-11.md`). The description's "also with the screen
   locked" depends on it.
10. **Reviewer location.** Run a few go/no-go prompts from a US location
    (`FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md` #10, #11, #19, #21) before submitting.
11. **Export compliance:** confirm from the signed archive, then set
    `ITSAppUsesNonExemptEncryption = NO` (section 6).
12. **Copyright holder** and the **App Review contact**: fill in `<copyright holder>`
    and `<owner contact>` in App Store Connect only.
13. **Primary language:** English (U.S.) is assumed, with German as a second
    localization. The German privacy policy is the binding one; that does not change
    the store's primary language.
14. **Territories:** which storefronts at launch. Coverage depends on data; no
    country is a target by itself.
15. **Content rights:** the app shows third-party content (Wikimedia Commons photos,
    OpenStreetMap-based data, Google search suggestions). Answer "Yes, I have the
    rights" only after checking attribution and licences are shown where required.
16. **EU trader status** (Digital Services Act): declare in App Store Connect. A trader
    must publish contact details on the store page; decide what is shown.

## 9. App Store Connect checklist (in order)

1. Join the Apple Developer Program (paid). Set `DEVELOPMENT_TEAM`.
2. Agreements, Tax and Banking: accept the Paid Apps Agreement; add tax and bank
   details. Set EU trader status. A trader's address and phone number are shown
   publicly on the EU store page; for a private-person account use a business
   address or a separate number if the home address should stay private.
3. Certificates, Identifiers & Profiles: App ID `com.trailmind.app` with App Attest
   (DeviceCheck). Add WeatherKit later, when weather is switched on.
4. App Store Connect → New App: iOS, name `Wanderful: AI Route Planner`, primary
   language English (U.S.), bundle ID `com.trailmind.app`, SKU of your choice.
5. App Information: subtitle (EN/DE), category Navigation + Travel, privacy policy URL
   per language, content rights, age rating questionnaire (section 4).
6. Subscriptions: create the group (e.g. "Wanderful Premium"), add
   `com.trailmind.app.premium.annual` (1 year, USD 39.99 / EUR 39.99, introductory
   offer 7-day free trial) and `com.trailmind.app.premium.weekly` (1 week, USD 5.99 /
   EUR 5.99; raised from 3.99 by the owner on 2026-12-06). Add display name and description in EN and DE, a review screenshot of
   the paywall, and review notes.
7. Connect Superwall to App Store Connect; promote the code-first route paywall 302366
   (`superwall/`, PR #85) and point campaign 107450's variant from 267685 to it; enable the
   placement (Open questions 7).
8. App Privacy: enter the answers from section 3; publish.
9. Pricing and Availability: price Free; choose territories.
10. Set the Release configuration values (Open questions 1), archive, check the
    archive with the release verifier, upload. Answer export compliance.
11. TestFlight: install the build; run the review-notes steps, a sandbox purchase,
    restore, cancel and the go/no-go prompts.
12. Version 1.0 page, EN and DE: screenshots (section 7), promotional text,
    description, keywords, support URL, marketing URL, copyright.
13. Select the build. Add both subscriptions to this version (the first subscription
    must be submitted together with an app version).
14. App Review Information: sign-in required **off**, contact `<owner contact>`, notes
    from section 5.
15. Version release: choose "Manually release this version".
16. Before pressing Submit: run the review-risk checks in section 10.
17. Submit for review.

## 10. Review-risk checks before submitting (researched 2026-12-07)

The most common 2026 rejections, mapped to this app. Sources are mostly developer
forums and blogs, not Apple statistics; check the current
[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

| Guideline | Typical rejection | Status / check before submitting |
|---|---|---|
| 2.1 App completeness | Crash, content does not load, purchases not visible during review | Reviewers often test from the USA, on iPhone and sometimes iPad. Public backend lane live; plan 3–4 US prompts (e.g. a loop near Denver, an A-to-B hike in California) on the TestFlight build. Paywall products load only when the Paid Apps Agreement is active, tax and banking are complete and both subscriptions are "Ready to Submit". |
| 2.1(b) IAP not submitted | First subscriptions not attached to the version | Known App Store Connect issue: the version page sometimes hides the In-App Purchases section, and "Submit" on a subscription alone sends it separately. Before submitting, open App Review → Draft Submissions and confirm the version **and** both subscriptions are listed. |
| 3.1.2 Subscriptions | Trial on/off toggle (rejected since Jan 2026); trial shown more prominently than the billed price; missing renewal terms, restore, Terms or Privacy links | Paywall 302366 has no toggle; plan price is the large figure on each card; timeline shows "Day 7 — first charge of {price}"; renewal text, Restore, Terms (Apple EULA) and Privacy are present. Restore also in Profile. |
| 5.1.1 Privacy | Broken policy link; App Privacy answers that do not match the app or its SDKs | Policy URLs answer 200 (checked 2026-12-07). Enter section 3 exactly, including the Superwall SDK data. Policy names the Superwall route parameters, including the abstract route shape (2026-12-07). |
| 5.1.2(i) Third-party AI | Personal data sent to an external AI without naming it and asking first | One-time consent before the first online request names Google Gemini (`OnlinePlanningConsent.swift`). Keep it on in the Release build. |
| 2.5.4 Background location | Reviewer cannot see why the location background mode is needed | Review notes (section 5) explain Route Guidance with the screen locked; the free first route lets the reviewer start guidance without paying. |
| 2.3 Metadata | Screenshots or text that do not match the app; features not live; discount prices in store images (2.3.14) | Weather is not advertised. Screenshots: real app screens only, no "Save 87%" or prices in the images. |
| 5.1.1(v) Account deletion | Account creation without in-app deletion | Not applicable: accounts are hidden in V1 (Account section only appears when `WanderfulAccountAccess.make()` returns an account). |
| 1.5 Support URL | Support link does not work | `/support` answers 200 (checked 2026-12-07). |
| Tooling | Builds must use Xcode 26 or later (since April 2026) | Local Xcode 26.5. |
