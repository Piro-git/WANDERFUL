# Task handoff: Routenvarianten im Dynamic-Research-Pfad

- Task / branch: `claude/route-variants` (von `origin/main` @ `0cf33fc`)
- Status: Analyse fertig, ready for review (nur Doku, kein Code geändert)
- Last writer: local; aktiv. Scope nur `backend/` + diese Datei; iOS gehört `codex/trailbuddy-redesign-2`.
- Goal: Klären, warum eine echte Rundtour-Planung (2026-11-10, `POST /api/llm-plan-route`,
  `acceptedCount: 1`) nur eine Route liefert, was 2–3 Varianten kosten würden und ob die
  Gesamtdauer (web ≈ 19,6 s + currentInformation ≈ 19,4 s + quality ≈ 12 s) sinken kann.

## 1. Befund: Eine Route ist Design, kein Bug und kein Budget-Limit

Die Anfrage lief über **Schema 3 (Dynamic Research)**, nicht über den älteren LLM-First-V1-Orchestrator.

- `backend/src/llmPlanning/llmFirstPlanningEndpoint.js:148-155`: Der Dynamic-Zweig ruft
  `planDynamicResearch` auf und antwortet mit `{ schemaVersion: 3, state: "routed", route }`,
  also mit **einer** Route. `acceptedCount = 1` ist dort fest gesetzt; der Log-Wert misst nichts.
- `backend/src/dynamicResearch/planner.js:618-708`: Der Planner gibt die **erste** Geometrie zurück,
  die GraphHopper, die lokalen Bedingungen und das Quality Review bestanden hat. Danach wird nichts
  mehr gesucht.
- `docs/handoff/DYNAMIC_RESEARCH_ARCHITECTURE_2026-09-07.md` (Schritt 3) beschreibt das ausdrücklich:
  *„Permit a small number of distinct revised itineraries, never automatic seed-search fallback or
  repeated identical routes.“* Das Budget `DYNAMIC_LIMITS.routes = 5` ist für **Korrekturversuche**
  gedacht (abgelehnte Geometrie, Quality-Revision, Wunsch-Reparatur), nicht für Varianten.
- Kein Limit hat Varianten verhindert. In der Produktionsplanung wurde 1 von 5 Routenversuchen
  genutzt, 0,5 s Routing-Zeit, und die 115-s-Deadline (`PLANNING_TIME.plannerMaximumMs`) wurde nicht
  erreicht.
- Der iOS-Client (`TrailMind/Services/DynamicResearchPlanningClient.swift`, nur gelesen) liest genau
  `object["route"]`. Mehrere Karten gibt es nur für die anderen Pfade.

### Vergleich mit den älteren Pfaden

| Pfad | Varianten | Mechanismus |
|---|---|---|
| Schema 3 Dynamic Research (Produktion, diese Anfrage) | **1** | Gemini wählt recherchierte Stopps aus, GraphHopper misst eine Via-Punkt-Route, Quality Review |
| LLM-First V1 (`llmFirstPlanningOrchestrator.js`) | bis 3 | Das LLM schlägt bis zu 3 Stopp-Listen vor (`maximumCandidates: 3`, `maximumGraphHopperCalls: 4`). Nach `deduplicateAndRank` kommen bis zu 3 echte Routen zurück. Fallback ist ein `round_trip` mit nur Seed 11. |
| Alter iOS-Direktpfad (AGENTS.md) | 3 | `round_trip`-Seeds 11/29/47 bzw. `alternative_route` |

Technische Grenze: GraphHopper `round_trip` erlaubt nur **einen** Punkt
(`routeValidation.js` `validateModeFields`). `alternative_route` ist nur Punkt-zu-Punkt ohne
Via-Punkte möglich. **Seeds und `alternative_route` lassen sich also nicht auf eine recherchierte
Stopp-Auswahl anwenden.** Eine Seed-Runde ohne Stopps wäre eine *unrecherchierte* Route. Das verbietet
die Architekturregel oben als automatischen Fallback, und sie dürfte nicht als „recherchierte Variante“
erscheinen.

## 2. Kosten von 2–3 echten Varianten

### Empfohlene günstige Variante: aus derselben Recherche ableiten (kein neuer Modell-Turn)

Nach dem Quality Review der Hauptroute ist alles vorhanden, was Varianten brauchen: die Registry
`places` (gefundene Orte inkl. Access-Prüfung), `circuitShapingPlaces` und `buildCircuitCandidates`
(`circuitRouting.js`), `conditionSnapshot` und `wishCoverage`. Mögliche Kandidaten, jeweils **ein**
GraphHopper-Call:

1. **Anderer Kreis**: der nächstbeste noch nicht versuchte Kandidat aus `buildCircuitCandidates`,
   also andere verifizierte Shaping-Knoten mit derselben Highlight-Reihenfolge. Eine Umkehrung zählt
   ausdrücklich nicht als neuer Kreis.
2. **Kürzer**: ein optionaler, nicht als Pflicht markierter Stopp fällt weg.
3. **Länger / mehr Höhe**: Ein weiterer bereits entdeckter, nicht ausgeschlossener Ort wird eingefügt.
   Bevorzugt werden die vom Modell gewählten Arten oder Orte aus `spatialSelectionHints`.

Jeder Kandidat durchläuft unverändert `createDynamicItineraryRouter`, also dieselben Prüfungen:
Snap/Approach ≤ 100 m, Backtracking, harte Grenzen und ±20/30 % Zieldistanz. Danach folgen
`conditionsForRoute` und eine deterministische Wunsch-Prüfung. Labels wie „Closest match“, „Shorter
loop“, „Longer loop“, „More elevation“ und „Easier option“ entstehen nur aus `statistics` (Distanz,
Anstieg, Dauer). Eine nicht bestandene Variante wird nur weggelassen und nie als Fehler gezeigt.

| Größe | Aufwand / Kosten |
|---|---|
| GraphHopper-Calls | +2 (bzw. +1 bis +3, wenn Kandidaten scheitern). Das passt in das Code-Maximum `routes` = 5; bei dieser Planung waren dann 4 frei. Ob Produktion das Limit per `DYNAMIC_RESEARCH_MAX_ROUTES` senkt, wurde nicht geprüft, weil keine `.env`-Werte gelesen wurden. Wenn die Hauptroute schon Korrekturen verbraucht hat, gibt es entsprechend weniger oder keine Varianten. |
| Zeit | Produktion: Routing 0,5 s pro Call. Mit 2 parallelen Workern sind das etwa **+0,5–1,5 s**. Hinzu kommen Bedingungsdaten, wenn ein Korridor aus dem bereits geprüften Gebiet herausragt (Overpass/Quellen, begrenzt durch `localSources`). |
| Gemini-Calls | **0** zusätzlich, wenn Varianten *kein* eigenes Quality Review bekommen. Mit Review wären es +1 Generation und etwa +12 s pro Variante. Das ist nicht empfohlen; das `qualityReviews`-Limit liegt ohnehin bei 2. |
| Medien | Fotos von Stopps, die auch in der Hauptroute vorkommen, werden wiederverwendet. Für neue Stopps nur, solange `enrichments`/`photos` (3) reichen, sonst ohne Foto. |
| Tagesbudget | Unverändert. `DYNAMIC_RESEARCH_REQUEST_COST = 12` wird pauschal pro Anfrage abgebucht (`AUTHORIZATION_COST`), nicht pro GraphHopper-Call. `dailyRequestLimit` (≤ 10 Anfragen/Tag) zählt Anfragen. Kontingentkosten beim Provider steigen um ca. 2 Routing-Requests pro Planung; den genauen Credit-Preis pro Request müsste man im GraphHopper-Vertrag prüfen. |
| Antwortgröße | Pro Variante eine unvereinfachte Geometrie. Das bleibt deutlich unter `maximumResponseBytes` (4 MB), sollte aber mit einer Fixture gemessen werden. |

**Trust-Regeln für Varianten:** Varianten bekommen kein Quality-Review-Siegel. In der Antwort sind sie
als `reviewState: "geometry_checked"` markiert. Current-Information-Recherche gilt nur für den
Korridor und die Stopps der Hauptroute. Bei abweichenden Stopps setzt der bestehende
`conditionsForRoute`-Pfad die Quelle schon heute auf `not_checked` / `final_itinerary_changed`; das
muss in der UI sichtbar bleiben.

### Teure Alternative: Recherche oder Modell wiederholen

Wenn Gemini 2–3 Itinerare erzeugt und jedes ein Review bekommt, kostet jede weitere Variante etwa
+1 Selection-Turn (ca. 5–10 s), +1 Quality Review (ca. 12 s) und ggf. current information
(ca. 19 s). Das wären **+20–40 s pro Variante**, und `qualityReviews: 2` / `generations: 16` würden
schnell erreicht. Nicht empfohlen.

## 3. Gesamtdauer: Lassen sich web und currentInformation parallelisieren?

Sie laufen nicht einfach „nacheinander, aber unabhängig“. Der kritische Pfad in `planner.js` ist:

`collectConditions` → **web** (Grounded Research, Z. 303-313) → initiale Kategorie-Suche →
Access → Selection-Turns (3) → route → **currentInformation** (Z. 571-597) → sourceDocuments →
**quality** (Z. 636-671) → Medien (≤ 10 s) → Antwort

- **currentInformation hängt von der gemessenen Route ab.** Es bekommt `area: corridor`, `path` und
  `routePlaces: selected`. `validateConditionExtraction` → `geographicEvidence` in
  `genericConditions.js` akzeptiert eine Meldung nur, wenn sie geografisch zu Start oder
  Routen-Stopps passt. `currentInformationScope` speichert Korridor und Stopp-IDs. Parallel zu web
  liefe es nur auf der Anker-Box ohne Stopps: Meldungen zu Gipfeln oder Hütten an der Route würden
  verworfen, und die Abdeckung würde als `final_itinerary_changed` herabgestuft. Das wäre ein echter
  Trust-Rückschritt. **Nicht empfohlen.**
- Zusätzlich verbietet `callBudget.run` gleichzeitige Stages (`stage!==null` →
  `invalid_call_stage`). Das betrifft heute nur das Acceptance-Skript, wäre aber ein weiterer Umbau.

Realistischere Einsparungen, nach Nutzen und Risiko sortiert:

| Option | Ersparnis | Risiko | Aufwand |
|---|---|---|---|
| A. Medien (`finalPlaces`, Wikidata/Commons) spekulativ **parallel zum Quality Review** starten. Bei `revise`/`reject` verwerfen. | bis ≈ 10 s | niedrig–mittel. Bei einer Revision ist das Enrichment-Budget (3) teilweise verbraucht; dafür ein eigenes Teilbudget reservieren. | ~1 Tag inkl. Tests |
| B. Initiale Kategorie-Suche (`initialPlaceSearch`, hängt nur von `request` ab) und `collectConditions` **parallel zu web** starten. Die History-Reihenfolge (web-Block vor Discovery) bleibt erhalten. | Dauer von Overpass-Suche + Bedingungen (im Log nicht ausgewiesen, typisch 1–5 s) | mittel. Der Planner-Kommentar „Discovery and routing remain sequential“, das globale `diagnosticStage` und das `sourceUnavailable`-Circuit müssen nebenläufig sicher werden. | ~1–2 Tage |
| C. currentInformation **parallel zum Quality Review**. Blockierende Meldungen werden weiter deterministisch über `conditionsForRoute` vor der Finalisierung geprüft (Z. 680-681). | ≈ 12 s | mittel–hoch. Der Reviewer sähe die aktuellen Infos nicht mehr, und sein Urteil zu Bedingungen würde schwächer. | ~2 Tage, Produktentscheidung nötig |
| D. Web-Research-Prompt bzw. Grounding-Umfang verkleinern | unbekannt | Qualität | nur mit Live-Messung |

## Empfehlung

1. **Varianten (Priorität):** Option „aus derselben Recherche ableiten“, als *additives*
   Schema-3-Feld `route.alternatives: [...]` (max. 2). Der aktuelle iOS-Client ignoriert unbekannte
   Schlüssel; erst ein späteres iOS-Update auf `codex/trailbuddy-redesign-2` oder danach zeigt sie an.
   - Aufwand Backend: ~1,5–2 Tage. Dazu gehören ein Variantenschritt nach dem Hauptroute-Review in
     `planner.js` (eigene Funktion, gleicher `perform`/Deadline-Schutz, nur wenn
     `deadlineAt - now() > mediaAndReturnReserve + ~3 s`), Labels aus Messwerten, Dedupe per
     Geometrie-Signatur, Diagnosefeld `variantCount` und Fixture-Tests (keine Variante bei
     erschöpftem `routes`-Budget, abgelehnte Varianten fehlen still, Labels nur aus `statistics`,
     Required-Stopps bleiben in allen Varianten, Deadline-Abbruch liefert die Hauptroute).
   - Aufwand iOS: separat, auf dem iOS-Branch (Kartenliste, Label-Chips, Hinweis „Geometrie
     geprüft, keine eigene Bewertung“).
   - Kosten: +≈2 GraphHopper-Requests, +≈1 s, 0 Gemini, Tagesbudget unverändert.
   - Risiko: niedrig für Wahrhaftigkeit, solange Varianten klar als ungeprüft gegenüber dem Review
     markiert sind. Rückfall ist trivial (nur Hauptroute). Die Architekturregel „no automatic
     seed-search fallback“ bleibt gewahrt, weil keine Seed-Runden ohne Recherche entstehen.
   - Vor dem Umbau mit dem Owner klären: Ist eine Variante ohne eigenes Quality Review akzeptabel?
     Diese Produktentscheidung ist nicht im Code ablesbar.
2. **Dauer:** zuerst Option A (Medien parallel zum Review), danach B. Option C nur nach ausdrücklicher
   Produktentscheidung. web ‖ currentInformation **nicht** umsetzen.
3. **Diagnose (klein, optional):** `acceptedCount` im Dynamic-Pfad ist eine Konstante. Ein
   `routeAttemptCount` bzw. später `variantCount` im Completion-Log würde Live-Messungen
   aussagekräftiger machen.

Es wurde kein Code-Fix umgesetzt. Es gibt keinen Bug, und jede Variantenlösung ändert den
Antwortvertrag und braucht eine Produktentscheidung, also kein „kleiner, eindeutiger Fix“.

## Checks

- Offline (Fixtures, keine Live-Calls): `node --test test/dynamicResearchPlanner.test.js
  test/circuitRouting.test.js test/dynamicResearchLatency.test.js test/dynamicResearchEndpoint.test.js`
  → 62 pass / 0 fail (Baseline auf `main`, da kein Code geändert).
- Nicht ausgeführt: komplette `npm test`-Suite, Live-Planung, GraphHopper/Gemini, iOS/Xcode
  (laut Auftrag ausgeschlossen).
- Zeitangaben für Selection-Turns und Overpass stammen nicht aus dem gelieferten Log und sind
  Schätzungen.

## Remaining and next action

- Owner-Entscheidung: Varianten ohne eigenes Quality Review mit Hinweis ja/nein; Option C ja/nein.
- Danach: Backend-Umsetzung von Empfehlung 1 auf diesem Branch, anschließend Option A. Den iOS-Teil
  mit dem Owner des iOS-Branches abstimmen.

## Continuation

Diesen Branch fetchen, Commit prüfen, diese Datei lesen. `main` enthält diese Analyse erst nach dem
Merge des Draft-PRs.
