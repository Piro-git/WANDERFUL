# Task handoff: Datenschutz zum App-Start (A3, ergänzt durch A7)

- Branches: `codex/launch-privacy` (A3) und `codex/launch-chat-pack` (A7, mit Buddy-Chat),
  beide auf `codex/app-store-launch`
- Status: Texte fertig. Entwurf, keine Rechtsberatung. Nichts davon ist live.
- Geändert: Datenschutz DE/EN, Hilfe, `APP_STORE_SUBMISSION_V1.md`,
  `DATA_FLOW_RETENTION_AND_DELETION.md`, `TESTFLIGHT_ACCEPTANCE_V1.md`

Unten stehen die Änderungen für `TrailMind/**` und `backend/src/**`. Diese Dateien
gehören einem anderen Agenten. Abschnitt 1, 5 und 6 nach `codex/buddy-chat`
(521af70), Abschnitt 2 bis 4 nach fbc00ab.

## 1. Einwilligung, endgültige Texte: `TrailMind/Services/OnlinePlanningConsent.swift`

Der Chat-Zweig hat schon Version 5. Hier ist alles zusammen: Chat plus die Ergänzungen
von A3 (genaue Koordinaten an Gemini, OpenStreetMap und Wikidata). Jeden genannten Text
ganz ersetzen. Die Version bleibt 5, solange kein TestFlight-Build mit dem alten Text
verteilt wurde. Danach 6. Wer schon mit dem alten Text zugestimmt hat (eigenes
Test-iPhone), schaltet die Online-Planung einmal aus und wieder ein.

Zeile 9, Kommentar:
`/// Version 5 adds talking a tour over with Buddy, says that Gemini gets exact start and destination, and names the place services.`

Zeile 53, `steps`, Gemini, `detail`:
- EN: `is the AI that understands your request, writes Buddy’s answers and plans the route.`
- DE: `ist die KI, die deinen Wunsch versteht, Buddys Antworten schreibt und die Route plant.`

Zeile 54, `steps`, `service` der Recherche:
- EN: `Geoapify, OpenStreetMap (Overpass) and Wikidata`
- DE: `Geoapify, OpenStreetMap (Overpass) und Wikidata`

Zeile 62, `sharedData`:
- EN: `Wanderful sends your request, the planned time, relevant Trail Profile preferences and the exact start and destination to its server and to Google Gemini. If you plan from here, the start is your location. The routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) receives coordinates and routing preferences. GraphHopper, Geoapify, OpenStreetMap servers (Overpass), Wikidata and Wikimedia receive place names or areas. This includes follow-ups and retries. When you talk a tour over with Buddy, the conversation, the plan so far and the lengths and place names of your tours go to the server and to Google Gemini with every message, without your location. When you adjust a finished route, its path, its stops and your words go to the server. Google Gemini then receives only your words and place names. For photos, the app sends place IDs, filenames or rounded route points to Wikimedia, including on saved routes.`
- DE: `Wanderful sendet deine Anfrage, die geplante Zeit, passende Profilangaben und den genauen Start und das Ziel an seinen Server und an Google Gemini. Planst du von hier, ist der Start dein Standort. Der Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) erhält Koordinaten und Routenvorgaben. GraphHopper, Geoapify, OpenStreetMap-Server (Overpass), Wikidata und Wikimedia erhalten Ortsnamen oder Gebiete. Das gilt auch bei Rückfragen und neuen Versuchen. Wenn du eine Tour mit Buddy besprichst, gehen das Gespräch, der bisherige Plan sowie Längen und Ortsnamen deiner Touren mit jeder Nachricht an den Server und an Google Gemini, ohne deinen Standort. Wenn du eine fertige Route anpasst, gehen ihr Verlauf, ihre Stopps und deine Worte an den Server. Google Gemini erhält dann nur deine Worte und Ortsnamen. Für Fotos sendet die App auch bei gespeicherten Routen Ortskennungen, Dateinamen oder gerundete Routenpunkte an Wikimedia.`

Zeile 70, `askBody`:
- EN: `For planning, Wanderful sends your request, profile preferences and the exact start and destination to Google Gemini. If you plan from here, that is your location. When you talk with Buddy, Google Gemini receives the conversation. One routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) receives coordinates. Geoapify, OpenStreetMap servers (Overpass) and Wikidata receive place searches. Wikimedia receives rounded route points for photos.`
- DE: `Zur Planung sendet Wanderful deine Anfrage, Profilangaben und den genauen Start und das Ziel an Google Gemini. Planst du von hier, ist das dein Standort. Sprichst du mit Buddy, erhält Google Gemini das Gespräch. Ein Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) erhält Koordinaten. Geoapify, OpenStreetMap-Server (Overpass) und Wikidata erhalten Ortssuchen. Für Fotos erhält Wikimedia gerundete Routenpunkte.`

Zeile 76, `permissionScope` (galt bisher nur für Routen):
- EN: `By allowing, you confirm you’re 18 or older. Permission covers future routes and talks with Buddy. Turn it off in Profile.`
- DE: `Mit deiner Zustimmung bestätigst du, mindestens 18 zu sein. Sie gilt auch für spätere Routen und Gespräche mit Buddy. Im Profil widerrufbar.`

Zeile 110, `turnOffHint`:
- EN: `Wanderful will ask again before your next route request or message to Buddy.`
- DE: `Wanderful fragt vor deiner nächsten Routenanfrage oder Nachricht an Buddy erneut.`

Zeile 121, `settingFooter`, ganzer Text:
- EN: `Uses Google Gemini for planning and for Buddy’s answers, place services (Geoapify, OpenStreetMap, Wikidata), one routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) and Wikimedia for photos. Turn off to stop photo lookups. Wanderful will ask again before planning, talking with Buddy, checking reports or suggesting packing extras. Saved routes and conversations stay on this iPhone.`
- DE: `Verwendet Google Gemini für die Planung und Buddys Antworten, Ortsdienste (Geoapify, OpenStreetMap, Wikidata), einen Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) und Wikimedia für Fotos. Wenn du ausschaltest, stoppt die Fotosuche. Vor der Planung, einem Gespräch mit Buddy, dem Prüfen von Meldungen oder neuen KI-Packtipps fragt Wanderful erneut. Gespeicherte Routen und Gespräche bleiben auf diesem iPhone.`

`OnlinePlanningConsentTests` prüft Namen, „gerundete Routenpunkte“, „18“ und „Profil“.
Alles ist enthalten. Sinnvoll wäre ein Test, dass `sharedData` „Buddy“ nennt.

**Wenn alle Wege über openrouteservice laufen:** GraphHopper erst streichen, wenn der
Server es gar nicht mehr fragt, auch nicht für Ortsnamen
(`graphHopperGeocodingAdapter.js`). Bis dahin ist die längere Liste richtig.

## 2. Gemini speichert drei Aufrufe im Projekt: `store: false` fehlt

Jeweils im Google-Zweig eine Zeile ergänzen:
- `backend/src/parseIntent.js:351`, nach `input:` → `store: false,`
- `backend/src/preparation/preparationEndpoint.js:61`, nach `input:` → `store: false,`
- `backend/src/llmPlanning/adapters/selectedIntentPlanningAdapter.js:157`, nach `input:` → `store: false,`

## 3. GraphHopper-Routen ohne Quellenangabe

GraphHopper verlangt den Link zu OpenStreetMap und die Höhenangabe „Mapterhorn“.
Beides steht nur unter „Über“.

`TrailMind/Services/GPXExporter.swift:234`, für beide Sprachen gleich:

```swift
case .graphHopper:
    source = "Powered by GraphHopper (https://www.graphhopper.com/attribution/). Elevation data by Mapterhorn. Data from " + osm
```

`TrailMind/Views/Route/RouteDetailView.swift:794`: die Bedingung
`, evidence.provider != .graphHopper` entfernen und die Anzeige nach Anbieter wählen:

```swift
switch evidence.provider {
case .openRouteService:
    Text("© [openrouteservice](https://openrouteservice.org/) by HeiGIT · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)")
case .geoapify:
    Text("[Powered by Geoapify](https://www.geoapify.com/)")
case .graphHopper:
    Text("[Powered by GraphHopper](https://www.graphhopper.com/) · [Elevation data by Mapterhorn](https://www.graphhopper.com/attribution/)")
}
```

## 4. Satz in „Über“: `TrailMind/Views/Profile/TrailMindAboutContent.swift:43`

Nur Englisch im Quelltext. Nach „helps interpret the request and research route
context.“ ergänzen:
- EN: `It receives the exact start and destination.`
- DE: `Gemini erhält dabei den genauen Start und das Ziel.`

## 5. Buddy-Chat, Ergänzungen in der App

**Datenschutz-Seite in der App** (`TrailMindAboutContent.swift`, `allDataFlowItems`).
Der Chat fehlt dort. Neuer Eintrag nach „Your route request“, `id: "about.data.talks"`:
- Titel EN `Talks with Buddy`, DE `Gespräche mit Buddy`
- EN: `Buddy’s answers are written by the AI Google Gemini. With every message the app sends the conversation, the plan so far and the lengths and place names of your tours to Wanderful's backend, which passes them on to Gemini. Your location is not added. The backend does not store the conversation. Google keeps it for 55 days to detect abuse. On this iPhone it is a protected file, excluded from backups, until you choose Start over, delete the trip or remove the app.`
- DE: `Buddys Antworten schreibt die KI Google Gemini. Mit jeder Nachricht sendet die App das Gespräch, den bisherigen Plan sowie Längen und Ortsnamen deiner Touren an den Server von Wanderful, der sie an Gemini weitergibt. Dein Standort kommt nicht dazu. Der Server speichert das Gespräch nicht. Google bewahrt es 55 Tage auf, um Missbrauch zu erkennen. Auf diesem iPhone liegt es geschützt und nicht im Backup, bis du „Neu anfangen“ wählst, den Ausflug löschst oder die App entfernst.`

Die 55 Tage gelten mit dem bezahlten Gemini-Zugang. `privacyControlItems` braucht
denselben Löschweg: EN `Delete a conversation`, DE `Gespräch löschen`.

**Antwort melden.** Im Chat gibt es dafür nichts. Vorschlag im Menü „Mehr“ und bei
langem Druck auf eine Antwort:
- EN `Report an answer`, DE `Antwort melden`. Öffnet eine E-Mail an die
  Support-Adresse mit dieser einen Antwort, App-Version und Sprache. Der Nutzer sieht
  den Text und sendet selbst. So entsteht kein neuer Datenweg.

**KI-Hinweis.** „Buddy antwortet mit KI und kann sich irren“ verschwindet nach der
ersten Nachricht. Vorschlag: unter dem Titel dauerhaft EN `AI, can be wrong`, DE
`KI, kann sich irren`.

**Mikrofon.** Der Zwecktext nennt nur die Routenanfrage. Vorschlag für
`TrailMind-Info.plist`, `InfoPlist.xcstrings` und `release-contract.json` zusammen:
- EN: `Wanderful uses the microphone to turn what you say into text, for a route request or a message to Buddy.`
- DE: `Wanderful nutzt das Mikrofon, um deine Worte in Text umzuwandeln, für eine Routenanfrage oder eine Nachricht an Buddy.`

## 6. Buddy-Chat, Ergänzungen im Server: `backend/src/planTalk/talker.js`

- Zeile 35: Buddy soll fragen, „how fit everybody is“. Das lädt zu Gesundheitsangaben
  über Dritte ein. Vorschlag: `how far everybody likes to walk in a day`, dazu der Satz
  `Never ask about health or illness.`
- Nach Zeile 44 ergänzen: `No medical advice beyond calling for help. No romantic or sexual talk, no insults, no encouragement to drink. If someone may be in danger or wants to hurt themselves, say kindly that you cannot help with that and name 112 or the local emergency number.`
- Zeile 41 verbietet ihm, eine App oder ein System zu erwähnen. Auf „Bist du ein Mensch?“
  könnte er deshalb ausweichen. Ergänzen: `If asked, say plainly that you are an AI.`
- Der Aufruf setzt keine Sicherheitsfilter. Laut
  [Google](https://ai.google.dev/gemini-api/docs/safety-settings) sind die einstellbaren
  Filter ab Gemini 2.5 von selbst **aus**. Prüfen, ob die Interactions API sie annimmt,
  und für Belästigung, Hass, Sexuelles und Gefährliches einschalten.
- Blockiert Google eine Nachricht, sieht der Nutzer nur „Das kam bei mir nicht an“.
  Die Nachricht geht mit den nächsten 17 wieder mit, das Gespräch kann also hängen
  bleiben. Besser: eigene Antwort „Dazu kann ich nichts sagen“ und die Nachricht
  künftig weglassen.

## Tauschsätze auf den Datenschutzseiten

Alle Fassungen stehen in `datenschutz.html`, `privacy.html` und `support.html`, die noch
ungültigen als `class="draft"` mit gelbem Hinweis. Sie erscheinen nie auf der
veröffentlichten Seite. Zum Tauschen den ungültigen Absatz löschen, beim anderen Klasse
und Hinweis entfernen, dann `python3 make_site.py site` und
`python3 tools/check_site.py site`.

| Was | Wann einschalten |
|---|---|
| Buddy-Chat: Abschnitt „Gespräch mit Buddy“ in beiden Datenschutzseiten, je drei Fragen in der Hilfe | Sobald `/api/plan-talk` in Produktion läuft, spätestens vor dem ersten externen TestFlight-Test und der Einreichung |
| Routendienst, Fassung 1: Wandern über openrouteservice, Rest über GraphHopper | Sobald Wandern in Produktion über openrouteservice läuft |
| Routendienst, Fassung 2: alle Wege über openrouteservice | Sobald auch Trailrun, Rad, Kinderwagen und Rollstuhl umgestellt oder ausgeblendet sind |
| Gemini mit aktiver Abrechnung | Nach dem Kauf |

Für Gemini vorher in `make_site.py` (`LIVE_LEGAL_FORBIDDEN`) und in
`tools/check_site.py` die Sperre für „Projekt mit aktiver Abrechnung“ und
„project with active billing“ entfernen. Sie verhindert absichtlich, dass der Satz
vor dem Kauf erscheint.

## Geprüft

- `make_site.py site` ergibt wieder die eingecheckte Seite, `check_site.py site` bestanden
- `app-store-copy.py` und `test-app-store-copy.py` bestanden
- Nicht geprüft: echter Netzverkehr der App, echte Antworten von Buddy, Xcode-Build,
  Backend-Tests (kein Code geändert)
