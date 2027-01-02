# Task handoff: Datenschutz zum App-Start (A3)

- Branch: `codex/launch-privacy`, aufgebaut auf `codex/app-store-launch` (fbc00ab)
- Status: fertig. Entwurf, keine Rechtsberatung. Nichts davon ist live.
- Geändert: Datenschutz DE/EN, Hilfe, `APP_STORE_SUBMISSION_V1.md` Abschnitt 3,
  `DATA_FLOW_RETENTION_AND_DELETION.md`

Unten stehen die Änderungen für `TrailMind/**` und `backend/src/**`. Diese
Dateien gehören einem anderen Agenten. Zeilen nach Stand fbc00ab.

## 1. Zustimmung nennt nicht alles: `TrailMind/Services/OnlinePlanningConsent.swift`

Es fehlen: genaue Koordinaten und Startzeit an Gemini, OpenStreetMap-Server und
Wikidata als Empfänger, Geoapify auch für die Ortssuche.

Zeile 10: `currentVersion = 5`, sonst fragt die App niemanden neu. Kommentar dazu:
`/// Version 5 says that Gemini gets exact start and destination, and names the place services.`

Zeile 53, `service`:
- EN: `Geoapify, OpenStreetMap (Overpass) and Wikidata`
- DE: `Geoapify, OpenStreetMap (Overpass) und Wikidata`

Zeile 61, `sharedData`:
- EN: `Wanderful sends your request, the planned time, relevant Trail Profile preferences and the exact start and destination to its server and to Google Gemini. If you plan from here, the start is your location. The routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) receives coordinates and routing preferences. GraphHopper, Geoapify, OpenStreetMap servers (Overpass), Wikidata and Wikimedia receive place names or areas. This includes follow-ups and retries. When you adjust a finished route, its path, its stops and your words go to the server. Google Gemini then receives only your words and place names. For photos, the app sends place IDs, filenames or rounded route points to Wikimedia, including on saved routes.`
- DE: `Wanderful sendet deine Anfrage, die geplante Zeit, passende Profilangaben und den genauen Start und das Ziel an seinen Server und an Google Gemini. Planst du von hier, ist der Start dein Standort. Der Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) erhält Koordinaten und Routenvorgaben. GraphHopper, Geoapify, OpenStreetMap-Server (Overpass), Wikidata und Wikimedia erhalten Ortsnamen oder Gebiete. Das gilt auch bei Rückfragen und neuen Versuchen. Wenn du eine fertige Route anpasst, gehen ihr Verlauf, ihre Stopps und deine Worte an den Server. Google Gemini erhält dann nur deine Worte und Ortsnamen. Für Fotos sendet die App auch bei gespeicherten Routen Ortskennungen, Dateinamen oder gerundete Routenpunkte an Wikimedia.`

Zeile 69, `askBody`:
- EN: `For planning, Wanderful sends your request, profile preferences and the exact start and destination to Google Gemini. If you plan from here, that is your location. One routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) receives coordinates. Geoapify, OpenStreetMap servers (Overpass) and Wikidata receive place searches. Wikimedia receives rounded route points for photos.`
- DE: `Zur Planung sendet Wanderful deine Anfrage, Profilangaben und den genauen Start und das Ziel an Google Gemini. Planst du von hier, ist das dein Standort. Ein Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) erhält Koordinaten. Geoapify, OpenStreetMap-Server (Overpass) und Wikidata erhalten Ortssuchen. Für Fotos erhält Wikimedia gerundete Routenpunkte.`

`settingFooter`, nur der erste Satz:
- EN: `Uses Google Gemini, place services (Geoapify, OpenStreetMap, Wikidata) and one routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) for planning, and Wikimedia for photos.`
- DE: `Verwendet Google Gemini, Ortsdienste (Geoapify, OpenStreetMap, Wikidata) und einen Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) für die Planung und Wikimedia für Fotos.`

`OnlinePlanningConsentTests` prüft Namen und die Wörter „gerundete Routenpunkte“. Sie
sind enthalten. Die Testfälle zur Version brauchen zusätzlich Version 4 als ungültig.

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

## Tauschsätze auf den Datenschutzseiten

Beide Fassungen stehen in `datenschutz.html` und `privacy.html`, die ungültige als
`class="draft"` mit gelbem Hinweis „Tauschsatz“ oder „Swap sentence“. Zum Tauschen
den gültigen Absatz löschen, beim anderen Klasse und Hinweis entfernen, dann
`python3 make_site.py site` und `python3 tools/check_site.py site`.

Für Gemini vorher in `make_site.py` (`LIVE_LEGAL_FORBIDDEN`) und in
`tools/check_site.py` die Sperre für „Projekt mit aktiver Abrechnung“ und
„project with active billing“ entfernen. Sie verhindert absichtlich, dass der Satz
vor dem Kauf erscheint.

## Geprüft

- `make_site.py site` zweimal gleich, `check_site.py site` bestanden
- `app-store-copy.py` und `test-app-store-copy.py` bestanden
- Nicht geprüft: echter Netzverkehr der App, Xcode-Build, Backend-Tests (kein Code geändert)
