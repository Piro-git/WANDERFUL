# Bike Route Engine V1 – Entwurf

Status: Entwurf. Entschieden: zuerst `touring`, `road` und `gravel`, `mtb` später.
Phase 0 ist begonnen (Abschnitt 14). Stand: `main` vom 2026-11-18.
Ziel: Radrouten mit derselben Ausgabequalität wie Wanderrouten – oder besser –,
gebaut aus den vorhandenen Bausteinen, wo sie passen.

Leitregel bleibt unverändert: Absicht kommt aus Parser/Modell, Geometrie und
Zahlen kommen nur aus GraphHopper und OSM-Daten. Jede neue Kennzahl unten ist
eine Messung über GraphHopper-Path-Details oder OSM-Tags, nie eine Behauptung
über Sicherheit, Verkehr in Echtzeit oder Landschaft.

---

## 1. Ausgangslage (aus dem Code gelesen)

Was es heute für Rad gibt:

| Baustein | Stand für Rad | Ort |
|---|---|---|
| Aktivität `biking` in Intent, App, Onboarding | vorhanden | `parseIntent.js`, `AdventureModels.swift` |
| GraphHopper-Profil | nur `bike`; `mtb`/`racingbike` werden nur beim Decodieren erkannt, nie angefragt | `routeValidation.js:3`, `graphHopperProvider.js:655` |
| Custom Model | 2 Regeln (PRIMARY ×0,9, TRACK ×1,05) | `graphHopperProvider.js:290` |
| Path Details | `surface`, `road_class`, `hike_rating` (Wander-Wert) | `routeValidation.js:6` |
| Untertyp (Rennrad, Gravel, MTB, E-Bike) | Parser erkennt die Wörter, wirft den Typ aber weg | `parseIntent.js:22` |
| Research-Planer | meldet `biking_network_not_modeled` und bricht die Netz-Planung ab | `outdoorResearch/researchPlanner.js:241` |
| Circuit-Router (Loop-Formung) | funktioniert, aber Charakter-Bewertung ist Wander-Logik (Straßenanteil = schlecht) | `dynamicResearch/circuitRouting.js` |
| Nahe Formungspunkte | Overpass-Abfrage filtert nur `foot`/`access` – für Rad falsche Wege | `dynamicResearch/access.js:152` |
| Harte Vermeidung `majorRoads` | Erlaubt-Liste enthält `steps`, `footway`, `pedestrian` – für Rad ungeeignet | `dynamicResearch/routing.js` |
| iOS-Ranking | `HikingRouteQualityEngine` überspringt für Rad mehrere Ziele ersatzlos; `pathAndTrackPreference` belohnt Feldwege auch für Rennrad | `HikingRouteQualityEngine.swift:458ff` |
| Fahrzeit | GraphHopper-Standardzeit des `bike`-Profils, unabhängig von Radtyp und Belag | – |
| Bench | 2 von 30 Fällen sind Rad | `evaluation/routeQualityBench/cases.json` |

Kurz: Rad bekommt heute eine echte, aber *untypisierte* Route und wird dann mit
Wander-Maßstäben bewertet. Das ist der Hauptgrund für mittelmäßige Ausgabe, nicht
fehlende Infrastruktur.

---

## 2. Was „gute Radroute" messbar heißt

Qualität hängt fast vollständig vom Radtyp ab. Ein Feldweg ist für Gravel ein
Gewinn und für Rennrad ein Fehler. Deshalb ist der Radtyp das zentrale neue Feld.

| Radtyp | GH-Basisprofil | Will | Will nicht |
|---|---|---|---|
| `touring` (Trekking/Alltag/Tour, Default) | `bike` | Radwege, ruhige Nebenstraßen, ausgeschilderte Radrouten, gleichmäßige Steigungen | Hauptstraßen ohne Radweg, Schieben, grober Schotter |
| `road` (Rennrad) | `racingbike` → Fallback `bike` | Asphalt, guter Belag, Fluss (wenig Abbiegen), Anstiege nur wenn gewünscht | jeder unbefestigte Meter, Kopfsteinpflaster, Ampeldichte in Städten |
| `gravel` | `bike` + Gravel-Custom-Model | verdichtete unbefestigte Wege (`compacted`, `fine_gravel`, `gravel`), ruhige Wirtschaftswege | Matsch/`ground` in großen Anteilen, Singletrails, Hauptstraßen |
| `mtb` | `mtb` → Fallback `bike` | Pfade/Trails im gewünschten `mtb:scale` | Asphalt-Anteil hoch, Trails über der Fahrtechnik-Grenze |
| E-Bike | Modifikator auf obigen Typen | höhere Steigungstoleranz, längere Distanzen | – (betrifft Zeit- und Anstiegsbewertung, nicht das Netz) |

E-Bike ist bewusst ein Modifikator (`assist: true`), kein eigener Typ:
E-Trekking und E-MTB brauchen unterschiedliche Netze.

---

## 3. Architektur

```
Prompt
  └─ Intent (+ bikeType, assist, trafficTolerance, maxMtbScale)        [erweitern]
       └─ Bike Profile Resolver: Typ → GH-Profil + Custom Model + Path Details  [neu]
            └─ Candidate Generator (überproduzieren, 6–10 Kandidaten)          [neu, nutzt Circuit-Router]
                 ├─ GH round_trip, mehrere Seeds/Richtungen
                 ├─ Via-Loops über Radnetz-Knoten (OSM)                         [neu: Overpass]
                 └─ Research-Itinerary (bestehender dynamicResearch-Pfad)
            └─ Bike Character (Messung aus Path Details + 3D-Geometrie)         [neu]
                 └─ Hard Gates pro Radtyp                                       [neu]
                      └─ Ranking + Diversität (Top 3)                           [Circuit-Router + iOS-Engine verallgemeinern]
                           └─ Präsentation: Rad-Kennzahlen, ehrlich beschriftet [neu]
```

Wiederverwendet ohne Umbau:

- `graphHopperProvider.js`: Profil-Fallback bei `profile_unavailable`, Snap-Recovery,
  Fallback auf Standardmodus, wenn der Flexible Mode abgelehnt wird.
- `evaluateLLMRouteCandidateV1`: Geometrie-, Wegpunkt- und Statistik-Validierung.
- `measureRepeatedPath`, Loop-Form, Overlap und Detour aus `backtrackingGeometry.js`
  sowie die Geometrieanalyse in der iOS-Engine.
- `circuitShapingPlaces`/`buildCircuitCandidates`: die Formungslogik ist
  aktivitätsneutral; sie braucht nur Rad-Ziele als Eingabe.
- `access.js`: hat bereits `activityType === 'biking' ? 'bicycle' : 'foot'`
  für Zugangs-Tags; nur die Nahbereichs-Abfrage ist hart auf `foot` gesetzt.
- Wish-Check und Guide-Story (`wishCoverage.js`, `guideStory.js`): Wünsche wie
  Aussicht, See, Café bleiben gleich.
- Overpass-Resilienz (Replica-Failover, Cache) aus PR #25.
- Route Quality Bench: wird um Radfälle und Rad-Metriken erweitert.

Neu im Backend (Vorschlag `backend/src/routing/cycling/`):

- `bikeProfiles.js` – Typ → Profil, Custom Model, Path-Detail-Liste.
- `bikeCharacter.js` – Kennzahlen aus einer GraphHopper-Antwort (Abschnitt 5).
- `bikeGates.js` – harte Ausschlüsse je Typ (Abschnitt 6).
- `bikeNetworkTargets.js` – Overpass: Radnetz-Knoten und Radrouten-Relationen
  als Formungsziele (Abschnitt 4.3).

Neu in iOS:

- `ActivityRouteQualityPolicy` als Protokoll; `HikingRouteQualityPolicy` bleibt,
  dazu `CyclingRouteQualityPolicy`. Die Engine (Pareto-Ränge, Toleranzbänder,
  Erklärungen) bleibt eine; nur Ziele und Gates kommen aus der Policy.

---

## 4. Kandidatenerzeugung – hier entsteht die Qualität

Ranking kann nur auswählen, was erzeugt wurde. Heute kommen pro Anfrage wenige
Kandidaten aus einem Wander-tauglichen Modell. Für Rad überproduzieren wir
gezielt und filtern hart.

### 4.1 Custom Models pro Typ

Ausgangswerte zum Kalibrieren über die Bench, keine fertigen Konstanten.
Alle Regeln sind `priority`-Multiplikatoren; dazu `distance_influence` je Typ.

**touring**
- `road_class == PRIMARY` ×0,4; `SECONDARY` ×0,6; `TERTIARY` ×0,85
- `bike_network != MISSING` ×1,3 (ausgeschilderte Radrouten bevorzugen)
- `road_class == CYCLEWAY` ×1,2
- `get_off_bike` ×0,3 (Schiebestrecken)
- `surface == SAND || surface == GROUND || surface == DIRT` ×0,6
- `road_class == STEPS` ×0 (ausschließen)

**road**
- alle unbefestigten Beläge ×0,1 (`surface` ∉ ASPHALT/CONCRETE/PAVING_STONES)
- `surface == COBBLESTONE || smoothness == BAD` (und schlechter) ×0,3
- `road_class == PRIMARY` ×0,5 außerhalb von Orten (`road_environment`/`urban_density`
  wenn verfügbar), innerorts ×0,7
- `get_off_bike` ×0,05
- `distance_influence` niedrig: Umwege für bessere Straßen sind ok

**gravel**
- `surface == COMPACTED || FINE_GRAVEL || GRAVEL` ×1,3
- `road_class == TRACK && track_type ∈ {GRADE1, GRADE2}` ×1,2
- `surface == GROUND || DIRT || MUD || SAND` ×0,5
- `road_class == PATH` ×0,6 (meist Singletrail), `PRIMARY` ×0,3, `SECONDARY` ×0,5
- Asphalt neutral: Verbindungsstücke sind ok

**mtb**
- `mtb_rating > maxMtbScale` ×0 (harte Grenze aus Intent/Profil, Default S1)
- `road_class == PATH` ×1,3; `TRACK` ×1,1
- Asphalt-Hauptstraßen ×0,4

**Steigung (alle Typen, abhängig von `climbing`-Wunsch und `assist`)**
- `easy` / „flach": `average_slope > 6` ×0,6, `> 10` ×0,3
- „Anstiege erwünscht": keine Strafe, Ranking belohnt Höhenmeter-Fit stattdessen

> Phase 0 prüft, welche dieser Encoded Values der gehostete GraphHopper-Plan als
> Custom-Model-Bedingung **und** als Path Detail liefert (`bike_network`,
> `smoothness`, `track_type`, `mtb_rating`, `get_off_bike`, `average_slope`,
> `max_slope`, `max_speed`, `road_environment`, `urban_density`). Was fehlt, wird
> nicht vorgetäuscht: die Regel entfällt, und die Kennzahl gilt als „nicht verfügbar".

### 4.2 Round-Trip-Fächer

Für Loops ohne benannte Ziele: `round_trip` mit 4–6 Seeds **und** `heading`-Vorgaben
in 4 Himmelsrichtungen statt nur der festen Seeds 11/29/47. Das ergibt räumlich
verschiedene Loops. Bei Rad ist das besonders wichtig, weil 40–80 km-Loops
sonst oft auf derselben Hauptachse kleben.

### 4.3 Radnetz-geformte Loops (der größte Qualitätshebel)

Wanderformung nutzt heute Kreuzungen von Fußwegen nahe der Highlights. Das
Rad-Gegenstück sind Radnetze, die in OSM gut gepflegt sind:

- **Knotenpunktnetze** (`network:type=node_network`, `rcn_ref`/`lcn_ref`) in NL,
  BE, Teilen von DE und anderswo: Die Knoten sind ideale Via-Punkte, weil jede
  Verbindung zwischen zwei Knoten schon eine kuratierte Radstrecke ist.
- **Radrouten-Relationen** (`route=bicycle`, `network=icn|ncn|rcn|lcn`;
  `route=mtb` für MTB): Punkte entlang der Relation im passenden Abstand.

`bikeNetworkTargets.js` holt diese über Overpass im Radius ~0,35 × Zieldistanz
um den Start, mit denselben Grenzen und demselben Cache wie `access.js`. Daraus
werden `shaping`-Ziele im bestehenden Format von `circuitShapingPlaces`. Der
Circuit-Router wählt dann Kombinationen mit guter Loop-Form (`shapeScore`) und
lässt GraphHopper routen.

Wo es keine Netze gibt (das ist erwartbar und kein Fehler), bleibt der
Round-Trip-Fächer. Die Abdeckung wird pro Ergebnis offengelegt, nicht unterstellt.

### 4.4 Budget

GraphHopper-Calls sind heute pro Research-Anfrage begrenzt (`callBudget.js`).
Rad braucht mehr Kandidaten, aber `round_trip`-Calls sind günstig und brauchen
kein Modell. Vorschlag: eigener Rad-Kandidatenpool mit bis zu 8 Routing-Calls
außerhalb des Modell-Budgets. Feste Obergrenze, Abbruch, sobald 3 Kandidaten
ohne Schwäche (Abschnitt 6) vorliegen. Die Kosten im GraphHopper-Plan
(Flexible Mode) prüft Phase 0.

---

## 5. Bike Character – Messgrößen

Alle Werte sind Längenanteile über die Path-Detail-Intervalle, berechnet wie
`measuredStreetShare` (Intervalle müssen die ganze Geometrie lückenlos abdecken,
sonst `null`; unbekannt zählt nie als gut).

| Kennzahl | Quelle | Bedeutung |
|---|---|---|
| `trafficShare` | `road_class` ∈ MOTORWAY/TRUNK/PRIMARY/SECONDARY (`tertiaryShare` separat) | Anteil auf verkehrsreichen Straßentypen laut OSM-Klassifizierung; ein Radrouten-Abschnitt auf einer Hauptstraße bleibt eine Hauptstraße |
| `quietShare` | CYCLEWAY, TRACK, SERVICE, RESIDENTIAL, LIVING_STREET, PATH (fahrbar) | Anteil auf Radwegen und ruhigen Straßentypen |
| `networkShare` | `bike_network != MISSING` | Anteil auf ausgeschilderten Radrouten laut OSM |
| `pavedShare` / `unpavedShare` / `roughShare` | `surface`, `smoothness` | Belagsprofil |
| `surfaceFit` | Belagsprofil gegen Radtyp (Tabelle Abschnitt 2) | 0 = perfekt, 1 = ungeeignet |
| `pushShare` | `get_off_bike`, `road_class == STEPS` | Schiebestrecken |
| `maxSustainedGradient` | 3D-Geometrie: steilstes Stück über ≥ 200 m | gefühlte Härte, die Höhenmeter allein nicht zeigen |
| `climbPerKm` | `ascend` / km | Gesamtbelastung |
| `technicalMax` | `mtb_rating` | nur MTB |
| `flow` | Abbiegeanweisungen pro km aus `instructions` | wie oft man bremsen/abbiegen muss; wichtig für Rennrad |
| `repeat`, `overlap`, `loopShape`, `detour` | bestehende Geometrieanalyse | wie bei Wandern |
| `targetFit` | Distanz/Dauer gegen Wunsch | Toleranzband wie bei Wandern |
| `coverage` | Anteil der Geometrie mit bekannten Details | Vertrauen in alle oben |

`maxSustainedGradient` aus der Höhe: GraphHopper liefert die Höhe aus einem DEM.
Kurze Ausreißer (Brücken, Tunnel) werden durch das 200-m-Fenster gedämpft. Die
Anzeige lautet „steilstes Stück ca. 9 % (Höhenmodell)", nie „max. 9 %".

---

## 6. Harte Gates pro Typ

Ein Kandidat wird verworfen, nicht nur abgewertet, wenn:

| Typ | Gate |
|---|---|
| alle | `pushShare` > 5 % (MTB: > 10 %); Treppen auf der Route bei `road`/`touring` |
| alle | `trafficShare` > 25 % bei bekannter Abdeckung und `trafficTolerance != high` |
| `road` | `unpavedShare` > 3 % oder `roughShare` > 5 % |
| `gravel` | `unpavedShare` < 25 % (dann ist es keine Gravel-Route; Hinweis statt Ausschluss, wenn kein besserer Kandidat existiert) |
| `mtb` | `technicalMax` > `maxMtbScale` |
| `easy` / Familie / Anhänger | `maxSustainedGradient` > 8 % oder `climbPerKm` > 15 m |
| Loops | bestehende Grenzen für Backtracking, Overlap und Form |

Gates prüfen nur bekannte Daten. Bei schwacher Abdeckung wird der Kandidat
behalten, aber als „Datenlage begrenzt" markiert, so wie heute die
`…CoverageLimited`-Warnungen der Wander-Engine.

Wenn alle Kandidaten an einem Gate scheitern, liefern wir den besten mit
klarer Begründung („Keine Route mit weniger als 25 % Hauptstraßen gefunden;
diese hat 31 %") statt eines stillen Fehlschlags.

---

## 7. Ranking und Auswahl

Dieselbe Mechanik wie die Wander-Engine: Toleranzband für den Ziel-Fit, danach
Charakter in festen Stufen (5 %), damit wenige Meter nie entscheiden. Reihenfolge
pro Typ, also die Reihenfolge, in der Fahrende es spüren:

- **touring:** traffic → push → surfaceFit → gradient (wenn gentle) → network → repeat → targetFit
- **road:** surfaceFit → traffic → flow → gradient/climb-Fit → repeat → targetFit
- **gravel:** surfaceFit → traffic → push → repeat → network → targetFit
- **mtb:** technical-Fit → surfaceFit (Trail-Anteil) → push → repeat → targetFit

Diversität: Die Top 3 dürfen sich höchstens zu 50 % in der Geometrie überlappen
(Wiederverwendung der Near-Duplicate-Prüfung). Labels nur aus Messwerten:
„Ruhigste", „Meiste Radwege", „Am glattesten", „Weniger Anstieg", „Passend zur Distanz".

Im Backend ersetzt `routeCharacter`/`betterCharacter` die feste Wander-Reihenfolge
durch eine Reihenfolge, die von der Aktivität und dem Radtyp abhängt. In iOS
liefert `CyclingRouteQualityPolicy` dieselbe Reihenfolge, damit Backend und App
nicht unterschiedlich ranken.

---

## 8. Fahrzeit

Die GraphHopper-Zeit des `bike`-Profils kennt weder Rennrad noch E-Bike. Vorschlag:
eine eigene, offengelegte Schätzung aus gemessenen Abschnitten.

- Grundgeschwindigkeit je Typ auf gutem Belag (touring 18, road 26, gravel 20,
  mtb 14 km/h; mit E-Bike +4), überschreibbar durch Onboarding/Profil.
- Abschläge je Belag (`unpaved` −15 %, `rough` −30 %, Schieben 4 km/h).
- Steigung: + Zeit pro Höhenmeter (ohne Unterstützung ca. 1 min / 10 hm, E-Bike ca. die Hälfte).

Anzeige: „ca. 2 h 40 (Schätzung für Rennrad)". Die GraphHopper-Zeit bleibt in den
Daten für Vergleich und Bench. Die Parameter werden über die Bench und Testfahrten
kalibriert, nicht festgeschrieben.

---

## 9. Intent und Profil

Neue Intent-Felder (Schema + Parser + iOS-Adapter):

- `bikeType`: `touring | road | gravel | mtb` (Default `touring`, wenn nichts genannt)
- `assist`: Boolean (E-Bike, Pedelec)
- `trafficTolerance`: `low | normal | high` („ruhig", „keine Straßen" → low)
- `maxMtbScale`: 0–3 („flowig", „anfängerfreundlich" → 0–1)
- `climbing`: `avoid | neutral | seek` („Höhenmeter sammeln", „Pässe" → seek)

`parseIntent.js` erkennt Rennrad/Gravel/MTB/E-Bike schon; die Wörter werden
nur auf `biking` gemappt. Das Mapping auf `bikeType` ist eine kleine Erweiterung.
Das Onboarding fragt Rad-Nutzende einmal nach dem Rad (4 Kacheln + E-Bike-Schalter).
Die Antwort wird Default im Profil, ein expliziter Prompt gewinnt immer.

---

## 10. Präsentation

Routenkarte und Detail zeigen statt Wander-Chips Rad-Kennzahlen, jeweils mit Quelle:

- „78 % Radwege und ruhige Straßen (OSM)"
- „62 % auf ausgeschilderten Radrouten (OSM)"
- „Belag: 91 % asphaltiert" bzw. für Gravel „54 % Schotter/verdichtet"
- „Steilstes Stück ca. 9 % (Höhenmodell)"
- „0,4 km Schieben" nur, wenn > 0
- Belagsband entlang der Route im Detail (die Oberflächen-Legende existiert schon)

Sicherheitstext ergänzen: „Verkehr, Baustellen und Wegzustand können abweichen.
Straßentypen stammen aus OpenStreetMap und sagen nichts über aktuelles
Verkehrsaufkommen." Keine Formulierungen wie „sicher" oder „verkehrsfrei".

---

## 11. Bewertung (Bench)

Ohne Messung ist „Qualität" nicht steuerbar. Erweiterung der Route Quality Bench:

- **20 neue Radfälle**, verteilt auf alle Typen, Loop und Punkt-zu-Punkt, mehrere
  Länder und Regionstypen (Stadtrand, Flachland mit Knotenpunktnetz, Mittelgebirge,
  Alpenrand, Gegend ohne Radnetz). Keine Region als Pflicht. Orte sind Testfälle,
  keine Abdeckungszusage.
- **Neue Metriken im Report:** Median `trafficShare`, `surfaceFit`, `pushShare`,
  `networkShare`, Gate-Ausfallrate, Anteil „keine Route", GraphHopper-Calls pro Fall.
- **Basislinie zuerst:** Die Bench läuft einmal auf dem heutigen Stand. Jede Phase
  muss gegen diese Basis besser sein, sonst wird sie nicht gemergt.
- **Menschliche Prüfung:** 10 Fälle pro Phase auf der Karte ansehen (Rubrik: würde
  ich das fahren? Wo nicht?). Messwerte können plausibel aussehen und trotzdem eine
  schlechte Route beschreiben.

---

## 12. Umsetzungsphasen

| Phase | Inhalt | Ergebnis |
|---|---|---|
| **0 – Provider-Beleg** | Skript: welche Profile (`bike`, `racingbike`, `mtb`), Encoded Values und Path Details liefert der gehostete Plan wirklich? Kosten Flexible Mode. Bench-Basislinie mit 20 Radfällen. | entscheidet, welche Regeln aus 4.1/5 umsetzbar sind |
| **1 – Typisiertes Routing** | Intent-Felder, `bikeProfiles.js`, Path-Detail-Allowlist um die belegten Details erweitern, Custom Models nur bei verfügbarem Flexible Mode (Abschnitt 14); die Wander-Annahmen beheben (Nahbereich-Overpass mit `bicycle`, `majorRoads`-Allowlist ohne Treppen/Fußwege bei Rad) | Routen passen zum Radtyp |
| **2 – Bike Character + Gates** | `bikeCharacter.js`, `bikeGates.js`, typabhängige Reihenfolge im Circuit-Router, `CyclingRouteQualityPolicy` in iOS | schlechte Kandidaten fallen raus, beste gewinnt |
| **3 – Kandidaten** | Round-Trip-Fächer, Radnetz-Formung (`bikeNetworkTargets.js`), eigenes Rad-Routing-Budget | spürbar bessere Loops |
| **4 – Präsentation** | Rad-Kennzahlen, Labels, Belagsband, Sicherheitstext, Onboarding-Frage | Nutzer sehen, warum die Route passt |
| **5 – Fahrzeit** | Schätzmodell je Typ, Kalibrierung | realistische Dauer, Dauerwünsche treffen |

Phasen 1 und 2 bringen den größten Teil des Gewinns bei kleinem Risiko. Phase 3
ist der größte Qualitätssprung bei Loops, hängt aber am Overpass-Budget.

---

## 13. Offene Entscheidungen

1. Reihenfolge der Radtypen: Empfehlung `touring` + `road` + `gravel` zuerst,
   `mtb` danach. Bei MTB ist die Fahrtechnik-Grenze sicherheitsrelevant, und die
   `mtb:scale`-Abdeckung in OSM ist lückenhaft.
2. GraphHopper-Plan: Reichen Flexible-Mode-Kontingent und Profile (Ergebnis Phase 0)?
   Falls nicht: eigene GraphHopper-Instanz mit Rad-Encoded-Values als spätere Option.
3. Darf die App Radrouten auch ohne Research-Pfad (offline/ohne Online-Planung)
   typisieren? Empfehlung ja: Profil und Custom Model brauchen kein Modell.

---

## 14. Stand Phase 0 (2026-11-18)

Gebaut und offline getestet:

- `backend/src/routing/cycling/bikeCharacter.js`: Messgrößen aus Abschnitt 5 aus einer
  GraphHopper-Antwort. Ein Anteil ist `null`, wenn die Detail-Intervalle die Geometrie nicht
  lückenlos abdecken. Die Steigung wird über ein Fenster von mindestens 200 m gemessen.
- `backend/evaluation/bikeProviderCapabilities/probe.js` mit
  `npm run eval:bike-provider-capabilities -- --key-file <datei>`: prüft mit etwa 35 Aufrufen
  die Profile `bike`, `racingbike` und `mtb`, die Path Details, den Flexible Mode und jede
  Custom-Model-Bedingung sowie Round Trips mit Richtungsvorgabe in 5 Ländern. Das Ergebnis
  (`receipt.md` und `result.json`, beide gitignored) enthält weder Key noch URL noch Geometrie.
- Route Quality Bench: 20 neue Radfälle (`bike:touring`, `bike:road`, `bike:gravel`;
  NL, DE, FR, DK, ES, IT, AT, UK, BE, US), Rad-Kennzahlen pro Route, Mediane pro Radtyp
  im Report und Vergleich mit der Basislinie.

### Provider-Beleg (2026-11-18, 14 Aufrufe)

Beleg: `docs/route-quality/bike-provider-capabilities-20261118/receipt.md`.

| Fähigkeit | Ergebnis |
|---|---|
| Profil `bike` | verfügbar |
| Profile `racingbike`, `mtb` | **nicht verfügbar** (der Account erlaubt nur `car`, `bike`, `foot`) |
| Path Details | **alle 13 geliefert**: road_class, surface, smoothness, track_type, bike_network, get_off_bike, mtb_rating, average_slope, max_slope, max_speed, road_environment, urban_density, road_access |
| Flexible Mode / Custom Models | **nicht verfügbar** („Free packages cannot use flexible mode") |
| Round Trip mit `headings` | funktioniert: 4 Richtungen ergeben 4 verschiedene Loops (25–33 km bei 30 km Ziel) |

Was das für den Entwurf heißt:

- **Abschnitt 4.1 (Custom Models pro Typ) ist mit dem heutigen Plan nicht umsetzbar.**
  Auch die bestehenden Präferenzregeln der App (`buildCustomModel`) fallen bereits heute auf
  den Standardmodus zurück.
- **Abschnitt 5 (Messung) ist vollständig umsetzbar.** Alle Messgrößen haben Daten:
  Radnetz-Anteil, Wegqualität, Schiebestrecken und Tempolimits kommen an.
- Rennrad und Gravel unterscheiden sich daher heute **nicht im Routing, sondern in der
  Auswahl**. Die Qualität entsteht durch mehr Kandidaten (Round-Trip-Fächer mit Richtungen,
  Varianten über `alternative_route`, Via-Loops über Radnetz-Knoten), durch harte Gates
  (Abschnitt 6) und durch das Ranking je Radtyp (Abschnitt 7).
- Mit einem bezahlten GraphHopper-Plan, der Flexible Mode und weitere Profile enthält, wird
  4.1 zusätzlich möglich. Das verschiebt die Kandidaten schon beim Routing in die richtige
  Richtung. Der Plan bleibt aber auch ohne Upgrade gültig.

Beobachtungen aus den Testrouten (Profil `bike`, je eine Route, keine Abdeckungszusage):
Utrecht 63 % und Freiburg 95 % auf ausgeschilderten Radrouten, Boulder 16 %. Keswick und
Boulder liegen bei 18–22 % auf verkehrsreichen Straßentypen. Die Belagsabdeckung schwankt
zwischen 48 % (Keswick) und 99 % (Utrecht); fehlender Belag muss also als „unbekannt"
angezeigt werden. `mtb_rating` war auf allen fünf Routen 0 (unbewertet). `max_speed` liefert
für unbekannt einen leeren Wert.

### Basislinie (2026-11-18, deployter Stand, 8 Radfälle)

Beleg: `docs/route-quality/bike-baseline-20261118/`. Die Messung lief über die
Personal-Test-Lane, also mit dem heute deployten Code. 7 von 8 Fällen wurden geroutet;
Münster scheiterte mit `research_budget_exhausted`.

| Befund | Messung | Folge für die Engine |
|---|---|---|
| Rennrad fährt über Schotter | Glatter Asphalt nur 35–68 %, unbefestigt 7–20 %, davon lose bis 5 % (alle 3 Rennradfälle) | Das Rennrad-Gate (≤ 3 % unbefestigt) würde heute jeden Fall verwerfen. Hier liegt der größte Gewinn. |
| Gravel sucht keinen Gravel | Potsdam 13 % unbefestigt, davon 10 % lose; Girona–Banyoles 25 % | Ranking nach `surfaceFit` je Typ; Kandidaten mit festem unbefestigtem Belag bevorzugen |
| Loops laufen doppelt | Utrecht und Potsdam je 36 % doppelt gefahren | Round-Trip-Fächer und das Wiederholungs-Gate auch für Rad |
| Verkehr ist kein Problem | verkehrsreiche Straßentypen 0–8 % | Gate bleibt, hat aber wenig Hebel |
| Tour ist schon gut | 62–66 % ruhig, 89–94 % glatt | Abschnitt 7 für `touring` darf nicht verschlechtern |
| Steilstes Stück | Median 13 % (Potsdam 12,7 % bei 461 hm, prüfen: mögliches Höhenmodell-Artefakt) | Fenster und Glättung an echten Routen prüfen, bevor ein Gate darauf baut |
| Wünsche | 86 % „teilweise passend"; Box Hill nur 1 von 2 Pflichtorten | nicht radspezifisch, außerhalb dieses Plans |

Der Straßenanteil der Wander-Bench (Median 61 %) ist für Rad kein Qualitätsmaß. Für Rad
zählen die Werte im Abschnitt „Rad" des Reports.

Noch offen:

- **Weitere Basislinie:** Die restlichen 14 Radfälle laufen an den nächsten Tagen über die Lane
  (etwa 10 Anfragen pro Tag).
- Die heutige Engine fordert nur `surface`, `road_class` und `hike_rating` an
  (`ROUTE_PATH_DETAILS`, `SAFE_DETAIL_FIELDS`). Eine Basislinie misst daher Verkehrs- und
  Belagsanteile, aber noch nicht Radnetz, Wegqualität oder Schiebestrecken. Phase 1 erweitert
  die Anforderung um die jetzt belegten Details.

---

## 15. Stand Phase 1 und 2 (2026-11-18, Branch, nicht deployt)

Phase 1 (Backend):
- Intent `bikeType` (`touring`, `road`, `gravel`, `mtb`) und `bikeAssist`, nur bei Rad. Die Worte
  im Prompt gewinnen über den Modellwert. Ein allgemeines „Radtour" bleibt ohne Typ.
- Rad-Research-Routen fordern `smoothness`, `track_type`, `bike_network`, `get_off_bike`,
  `max_speed` und `urban_density` an. Die Pfadprüfung (`routedAlternativesContract.js`) und der
  private Kampagnen-Replay akzeptieren diese Details und `null` als unbekannten Wert. Ohne diese
  Anpassung wäre jede Rad-Route als `malformed_geometry` verworfen worden;
  `test/bikeRouteDetails.test.js` sichert den ganzen Weg ab.
- Nahe Formungspunkte für Rad suchen Wege mit Fahrradfreigabe.

Phase 2 (Backend, `routing/cycling/bikeSelection.js`, im Circuit-Router):
- Belagsabweichung je Typ: Rennrad zählt jeden unbefestigten Meter und jedes Kopfsteinpflaster,
  Gravel will mindestens 40 % festen unbefestigten Untergrund, Tour verträgt verdichtete Wege und
  meidet lose Böden.
- Schwächen (Belag je Typ, Verkehr > 25 %, Schieben > 5 %, Wiederholung > 25 %, Anstieg bei
  „leicht") lösen einen weiteren, anderen Kandidaten aus. Rad nutzt dafür jetzt dieselben freien
  Routing-Aufrufe wie Wandern. Eine akzeptierte Route geht nie verloren.
- Die Rangfolge hängt vom Typ ab (Abschnitt 7) und vergleicht in festen Stufen.
- Fehlt `intent.bikeType`, wie bei der heutigen App, entscheidet der Prompt. So wirkt die
  Auswahl auch ohne App-Update.

Grenzen:
- Die Auswahl greift nur bei Loops mit Formungspunkten. Punkt-zu-Punkt-Routen und Loops ohne
  Formungspunkte bekommen weiterhin nur einen Kandidaten. Das löst Phase 3
  (Round-Trip-Fächer mit Richtungen).
- Die Schwellen sind Startwerte. Ob sie wirken, zeigt erst eine Bench-Messung nach dem Deploy
  gegen die Basislinie.
