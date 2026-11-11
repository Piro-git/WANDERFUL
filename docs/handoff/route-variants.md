# Task handoff: Routenvarianten im Dynamic-Research-Pfad

- Task / branch: `claude/route-variants` (von `origin/main` @ `0cf33fc`), Draft-PR #11
- Status: Backend umgesetzt, ready for review. Kein Merge, kein Deploy.
- Last writer: local; aktiv. Scope nur `backend/` + diese Datei. iOS gehört `codex/trailbuddy-redesign-2`.
- Goal: Rundtouren und Strecken liefern zusätzlich zur geprüften Hauptroute bis zu 2 echte,
  gemessene Varianten aus derselben Recherche. Fotos und Ortsinfos laden parallel zum Quality Review.

## Manual review correction (2026-11-11)

- Review found that comparing only the number of fulfilled wishes allowed a variant to lose
  a fulfilled peak wish while gaining a waterfall wish. An offline planner fixture reproduced
  this after an unsuccessful wish-repair attempt; the regression test failed before the fix.
- Variants now retain every primary `on_route` wish by its stable wish ID. New wishes may be
  fulfilled too; reordered coverage items and previously unmet wishes do not cause rejection.
- Final local validation: all 26 variant tests pass; JavaScript build checks all 550 files;
  full backend suite: 2,303 tests, 2,285 passed, 18 skipped, zero failures.
- No live planning or manual deployment. The reviewed correction is checkpointed on this task
  branch before the authorized GitHub merge. iOS variant presentation remains a separate task.

## Umsetzung (Owner-Freigabe vom 2026-11-11)

### Varianten (`backend/src/dynamicResearch/routeVariants.js`, `planner.js`)

- **Wann:** erst nachdem die Hauptroute GraphHopper, die lokalen Bedingungen und das Quality Review
  bestanden hat. Ohne zusätzlichen Modell-Turn und ohne zusätzliches Quality Review.
- **Kandidaten** werden aus der Orts-Registry derselben Anfrage gebildet, höchstens einer pro Art und
  höchstens 3 Versuche:
  1. `alternate_circuit` (nur Rundtour): nächster noch nicht versuchter Kreis aus
     `buildCircuitCandidates` mit verifizierten Shaping-Knoten. Umkehrungen zählen nicht.
  2. `fewer_stops`: ein optionaler Stopp fällt weg. Gewählt wird der mit der größten
     Luftlinien-Ersparnis; bei Strecken ist auch die direkte Start–Ziel-Linie möglich.
  3. `more_stops`: ein bereits gefundener, access-geprüfter, nicht ausgeschlossener Ort wird an der
     günstigsten Position eingefügt. Gleiche Kategorie wie vorhandene Stopps wird bevorzugt. Die
     Luftlinie ist auf ≤ 130 % des Ziels bzw. die harte Maximaldistanz begrenzt.
- Pflichtstopps (`requiredPlaceIds`) bleiben in jeder Variante. Bereits versuchte Itinerare
  (`routeKeys`, `candidateKeys`) werden nicht wiederholt, auch nicht umgekehrt.
- **Jede Variante durchläuft unverändert `deps.route`**, also `createDynamicItineraryRouter`
  mit Snap/Approach, Backtracking, harten Grenzen und Distanzfenster. Geliefert wird sie nur, wenn
  zusätzlich alle folgenden Bedingungen erfüllt sind:
  - Der Korridor liegt im bereits geprüften Bedingungsgebiet (`conditionSnapshot.area`). Es gibt
    keine Zusatzabfragen.
  - Es gibt keinen blockierenden Hinweis (`conditionsForRoute`). Wenn die Stopps von der Hauptroute
    abweichen, markiert der bestehende Code die Current-Information-Quelle ehrlich als
    `not_checked` / `final_itinerary_changed`.
  - Die Variante ist **nicht fast identisch** mit der Hauptroute oder einer früheren Variante. Als
    fast identisch gilt: ≥ 90 % der Länge liegen in beide Richtungen innerhalb von 40 m.
  - Sie verliert keinen Wunsch, den die Hauptroute erfüllt (`wishCoverage`, Anzahl `on_route`).
- **Budget und Zeit:** Jeder Versuch reserviert einen Slot aus dem vorhandenen `routes`-Limit
  (Code-Maximum 5, im Endpoint per `DYNAMIC_RESEARCH_MAX_ROUTES` begrenzt). Der eigene Timer liegt
  bei ≤ 8 s und höchstens bei Deadline − 3 s; unter 1,5 s Restzeit wird nichts versucht. Fehler,
  Ablehnungen, Timeouts und blockierte Provider führen zu weniger Varianten und erreichen die
  Hauptroute nicht. Nur ein Abbruch durch den Aufrufer stoppt die ganze Planung, wie bisher.
- **Medien für Varianten:** Es werden nur bereits abgeschlossene Fotos geteilter Stopps
  wiederverwendet; Varianten starten keine eigenen Wikidata- oder Commons-Abrufe. Neue Stopps haben
  `photo: null`.
- **Schalter:** `createDynamicDependencies` setzt `routeVariants: true`. Mit
  `DYNAMIC_RESEARCH_ROUTE_VARIANTS=disabled` gibt es nur die Hauptroute. Im Owner-Pfad wird der
  Schalter durchgereicht. Die festgeschriebenen Acceptance- und Kampagnen-Lanes laufen immer ohne
  Varianten, damit ihre Nachweise unverändert bleiben.

### Endpoint und Logging (`llmFirstPlanningEndpoint.js`, `privatePlanningDiagnostics.js`)

- `acceptedCount` ist jetzt `1 + Anzahl gelieferter Varianten` statt der festen 1. Der operative
  Logger bucketet den Wert wie bisher.
- Die privaten Diagnosefelder `diagnosticVariantAttempts` und `diagnosticVariantCount` enthalten
  nur Zahlen, keine Namen und keine Koordinaten.
- **Größenschutz:** Wenn die Antwort mit Varianten > 4 MB wäre, werden `alternatives` und `labels`
  entfernt und nur die geprüfte Hauptroute geliefert. `acceptedCount` ist dann 1.

### Medien parallel zum Quality Review (`planner.js`)

- `startMedia(selected)` startet Wikidata/Commons (wie bisher 2 Worker, ≤ 10 s, Budgets 3/3) **vor**
  dem Quality Review. Nach einer Annahme oder einem Review-Fallback wird das Ergebnis übernommen.
  Ersparnis: bis ≈ 10 s.
- **Revise:** Das spekulative Ergebnis wird nicht an das revidierte Itinerar gehängt. Laufende
  Abrufe pro Ort enden begrenzt im Hintergrund. Gemeinsame Stopps werden ohne zweiten Abruf
  wiederverwendet (Cache laufender Abrufe pro Ort). Ein gestoppter oder fehlgeschlagener Abruf darf
  innerhalb des Budgets erneut versucht werden.
- **Reject oder Fehler im Review:** Die Medien werden abgebrochen, der Fehler läuft unverändert weiter.
- Das Quality Review bekommt weiterhin keine Mediendaten; sein Kontext ist unverändert.
- **Option 3** (aktuelle Infos parallel zum Quality Review) wurde wie vereinbart **nicht** umgesetzt.

## API-Vertrag `route.alternatives` (Schema 3, additiv)

Antwort `POST /api/llm-plan-route`, `schemaVersion: 3`, `state: "routed"`. Alle bisherigen Felder
von `route` bleiben unverändert; Clients ohne Variantenunterstützung ignorieren die neuen Schlüssel.

```jsonc
{
  "schemaVersion": 3, "state": "routed",
  "route": {
    "...": "unveränderte Hauptroute (accepted, path, statistics, places, qualityReview, guide, ...)",
    "labels": ["closest_match"],          // nur vorhanden, wenn alternatives nicht leer ist; evtl. []
    "alternatives": [                      // fehlt ganz, wenn es keine Variante gibt; sonst 1–2 Einträge
      {
        "variantId": "variant-1",          // stabil innerhalb der Antwort
        "kind": "alternate_circuit" | "fewer_stops" | "more_stops",
        "labels": ["shorter", "easier"],   // Teilmenge, Reihenfolge wie unten, evtl. []
        "accepted": true,
        "qualityReviewed": false,          // immer false
        "reviewState": "geometry_checked", // immer dieser Wert
        "geometryProvider": "graphhopper",
        "statistics": { "distanceMeters": 0, "durationSeconds": 0, "elevationGainMeters": 0 }, // elevation kann null sein
        "path": { "...": "gleiches Format wie route.path (GraphHopper [lon, lat, ele])" },
        "stopVisits": [ { "placeId": "...", "targetKind": "...", "targetReached": true, "poiVisitConfirmed": false } ],
        "places": [ "gleiches Format wie route.places; photo nur von geteilten Stopps, sonst null" ],
        "localConditions": { "...": "gleiches Format wie route.localConditions (scope: route_corridor)" },
        "wishCoverage": { "...": "gleiches Format wie route.wishCoverage" },
        "limitations": [ "...", "This variant was measured by GraphHopper and checked against the same limits, but it was not separately quality-reviewed." ],
        "explanation": "optional, englischer Messsatz des Routers"
      }
    ]
  }
}
```

**Labels** werden nur aus gemessenen `statistics` berechnet. Feste Reihenfolge:

| Wert | Bedingung | Anzeige DE / EN |
|---|---|---|
| `closest_match` | eindeutig kleinste Abweichung `|Distanz − Zieldistanz|` über Haupt- und Varianten; bei Gleichstand oder ohne Ziel an keiner | „Am nächsten am Wunsch“ / „Closest match“ |
| `shorter` | Variante ≤ 90 % der Hauptroutendistanz | „Kürzer“ / „Shorter“ |
| `longer` | Variante ≥ 110 % der Hauptroutendistanz | „Länger“ / „Longer“ |
| `more_elevation` | Anstieg ≥ Hauptroute + max(50 m, 20 %) | „Mehr Höhenmeter“ / „More elevation“ |
| `easier` | Anstieg ≤ Hauptroute − max(50 m, 20 % der Variante) **und** Distanz ≤ 105 % der Hauptroute | „Einfacher“ / „Easier“ |

**Hinweise für die iOS-Anzeige:**

- Jede Variante mit demselben Pfad wie die Hauptroute verifizieren
  (`GraphHopperClient.verifiedBackendRoute`, `context.accepts`). Eine ungültige Variante wird weggelassen,
  ohne die Hauptroute zu verwerfen.
- Varianten sichtbar als „Geometrie geprüft, nicht eigens bewertet“ kennzeichnen. Sie haben kein
  Quality-Review-Siegel und keine Guide-Story.
- `kind` kann als neutrale Zusatzbeschreibung dienen („Anderer Rundkurs“, „Ein Stopp weniger“,
  „Ein Stopp mehr“). Labels nie aus `kind` ableiten, nur aus `labels`.
- Unbekannte zukünftige `kind`- oder `labels`-Werte ignorieren.

## Checks

- `npm ci` (gesperrte Abhängigkeiten, Cache im Temp-Ordner, danach gelöscht). Ohne `npm ci`
  scheitern 86 Tests auf unverändertem `main` an fehlenden Paketen (`pg`); das ist kein Codefehler.
- Baseline `main` mit Abhängigkeiten: `npm test` → 2277 Tests, 2259 pass, 0 fail, 18 skipped.
- Nach der Änderung: `npm test` → **2301 Tests, 2283 pass, 0 fail, 18 skipped**;
  `npm run build` → 550 Dateien, keine Fehler.
- Neu `backend/test/routeVariants.test.js` (24 Tests, nur synthetische Fixtures):
  - Kandidaten für Rundtour, Strecke und Shaping-Kreis; keine Umkehrung; Pflichtstopps bleiben.
  - Überlappung und Labels.
  - Planner bei Rundtour und Strecke.
  - Duplikatfilter, sowohl gegen die Hauptroute als auch zwischen Varianten.
  - Budget-Grenzfälle `routes` = 1 und 2, sowie Budget nach einer Korrektur.
  - Provider-Fehler und Ablehnungen; Gebiet außerhalb der geprüften Bedingungen; hängender Provider
    mit Timer.
  - Schalter in der Composition.
  - Medien: Reihenfolge (läuft vor Review-Ende), Fehlerisolation in beide Richtungen,
    Revise-Wiederverwendung, Reject-Abbruch, Fotos geteilter Stopps.
  - Endpoint: `acceptedCount` und keine Ortsdaten im Log; Größenschutz.
- Angepasst: Drei bestehende Testdateien prüfen exakte Provider-Zählungen für den Ein-Routen-Fluss
  (`dynamicResearchNativeFlow`, `workflowComposition`, `ownerDynamicPlanning`). Sie setzen jetzt
  `DYNAMIC_RESEARCH_ROUTE_VARIANTS: 'disabled'`; ihre Erwartungen sind unverändert. Die
  Varianten-Abrechnung decken die neuen Tests ab.
- Lokale Messung: `pathOverlap` braucht für 50k Punkte ≈ 0,2 s; echte GraphHopper-Pfade haben
  einige Tausend.
- Nicht ausgeführt, laut Auftrag: Live-Planung, GraphHopper, Gemini, Wikimedia, iOS/Xcode,
  Datenbank, Deploy.

## Remaining and next action

1. Review und Merge von PR #11 durch den Owner. Das Produktions-Backend deployt erst danach
   automatisch von `main`.
2. iOS (anderer Agent, nach dessen aktuellem Branch): `route.alternatives` gemäß Vertrag anzeigen.
3. Nach dem Deploy eine Live-Planung messen: `diagnosticVariantAttempts` / `diagnosticVariantCount`,
   die Phase `media` und die Gesamtdauer prüfen.
4. Optional später: Discovery parallel zu web (Analyse unten, Option B).

## Anhang: Analyse (2026-11-11, vor der Umsetzung)

- Der Dynamic-Research-Pfad lieferte per Antwortvertrag genau eine Route; `acceptedCount = 1` war fest
  gesetzt. Es war kein Bug und kein Limit: Von 5 Routenversuchen wurde einer genutzt, die
  115-s-Deadline wurde nicht erreicht. Die Architektur (`DYNAMIC_RESEARCH_ARCHITECTURE_2026-09-07.md`)
  verbietet automatische Seed-Fallbacks.
- GraphHopper `round_trip` (Seeds 11/29/47) erlaubt nur einen Punkt, `alternative_route` keine
  Via-Punkte. Deshalb entstehen Varianten aus der recherchierten Stopp-Auswahl und nicht aus Seeds.
- Kosten pro Planung: +1 bis +3 GraphHopper-Requests (meist 2), ≈ +0,5–1,5 s, 0 Gemini-Calls. Das
  Tagesbudget bleibt gleich, weil `DYNAMIC_RESEARCH_REQUEST_COST = 12` pauschal pro Anfrage gilt.
- web ‖ currentInformation ist **nicht** sinnvoll. currentInformation braucht den gemessenen
  Korridor und die Stopps (`geographicEvidence`, `currentInformationScope`).
- Weitere mögliche Zeitersparnis: Option B, also die initiale Kategorie-Suche und `collectConditions`
  parallel zu web (≈ 1–5 s, mittleres Risiko wegen globalem Diagnosezustand). Option C (aktuelle
  Infos parallel zum Review) wurde abgelehnt.

## Continuation

Diesen Branch fetchen, Commit prüfen, diese Datei lesen. `main` enthält diese Arbeit erst nach dem
Merge von PR #11.
