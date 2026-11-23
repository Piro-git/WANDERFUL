# Route-Qualitäts-Messung – Rad nach PR #38

9 Anfragen, gestartet 2026-11-21T12:29:06.725Z. Der Benchmark lief über die persönliche Test-Lane auf Produktionsstand `8ed316b`.

- Recherchemodus `web_and_map`.
- `bike_stop_approach` war aktiv. Der Lauf setzte `--client-feature bike_stop_approach`. Die Snap-Fehler in Keswick und Bergamo wurden mit dieser Einstellung beobachtet.

| Kennzahl | Wert |
|---|---|
| Route geliefert | 67 % |
| davon von der App gewählt (Rückfall) | 0 % |
| davon „teilweise passend" | 17 % |
| Intent richtig verstanden | 100 % |
| Wunsch-Arten auf der Route | 100 % |
| Pflichtwünsche auf der Route | – |
| Genannte Orte auf der Route | – |
| Abweichung Zieldistanz (Median) | 14 % |
| Abweichung Zieldauer (Median) | – |
| Straßenanteil (Median) | 69 % |
| Routen > 40 % Straße | 67 % |
| Doppelt gegangen (Median) | 10 % |
| Routen > 25 % doppelt | 33 % |
| Varianten pro Route | 0 |
| Planungszeit Median (s) | 63.6 |
| Planungszeit P90 (s) | 88.8 |
| KI-Aufrufe (Median) | 7.5 |
| Routing-Aufrufe (Median) | 2 |

## Rad

| Kennzahl | alle | gravel | mtb | road | touring |
|---|---|---|---|---|---|
| Geroutet / gemessen | 6/9 · 6 | 0/1 · 0 | 0/1 · 0 | 1/2 · 1 | 5/5 · 5 |
| Verkehrsreiche Straßentypen (Median) | 1 % | – | – | 6 % | 0 % |
| Routen > 25 % verkehrsreich | 0 % | – | – | 0 % | 0 % |
| Radwege und ruhige Straßentypen (Median) | 71 % | – | – | 72 % | 69 % |
| Glatt asphaltiert (Median) | 91 % | – | – | 79 % | 93 % |
| Unbefestigt (Median) | 2 % | – | – | 19 % | 2 % |
| Lose/weich unbefestigt (Median) | 0 % | – | – | 0 % | 0 % |
| Schieben/Treppen (Median) | 1 % | – | – | 0 % | 1 % |
| Steilstes Stück ≥ 200 m (Median) | 8 % | – | – | 11 % | 6 % |
| Abbiegungen pro km (Median) | 2.814 | – | – | 2.935 | 2.697 |
| Belag-Abdeckung (Median) | 98 % | – | – | 99 % | 97 % |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- plan_failed:research_no_acceptable_route: 3

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| uk-keswick-to-ambleside-bike | plan_failed (research_no_acceptable_route) | – | – | – | – | – | – | 4/4 | 44 |
| harz-bike-loop | plan_failed (research_no_acceptable_route) | – | – | – | – | – | – | 4/4 | 41 |
| nl-utrecht-touring-loop-40 | routed | 40.16 | 0 % | 40 % | 37 % | 0/0 | 0/0 | 3/3 | 91 |
| fr-tours-amboise-loire | routed | 27.06 | – | 38 % | 0 % | 0/0 | 0/0 | 2/2 | 84 |
| de-lindau-family-25 | routed | 28.51 | 14 % | 86 % | 16 % | 0/0 | 0/0 | 4/4 | 93 |
| dk-copenhagen-touring-30 | routed | 34.12 | 14 % | 68 % | 37 % | 0/0 | 0/0 | 4/4 | 68 |
| us-portland-touring-35 | routed | 39.92 | 14 % | 73 % | 4 % | 0/0 | 0/0 | 3/3 | 77 |
| it-bergamo-road-60 | plan_failed (research_no_acceptable_route) | – | – | – | – | – | – | 3/3 | 45 |
| de-frankfurt-feldberg-road | routed | 26.58 | – | 69 % | 1 % | 1/1 | 0/0 | 2/2 | 63 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.

## Befund (2026-11-21, Produktion `8ed316b`, enthält PR #38)

- **Utrecht routet jetzt**: 40,16 km bei 40 km Ziel. Vorher scheiterte der Fall mit `research_budget_exhausted` (Auflösungen 3/3). Allerdings sind 37 % der Strecke doppelt gefahren und 40 % liegen auf Straße.
- Neu gemessen und geroutet: Tours–Amboise (27,1 km), Lindau Familie (28,5 km), Kopenhagen (34,1 km), Portland (39,9 km), Frankfurt–Feldberg Rennrad (26,6 km). Kopenhagen ist zu 37 % doppelt gefahren, Lindau liegt zu 86 % auf Straße (überwiegend ruhige Straßentypen).
- **harz-bike-loop (MTB)**: Alle 5 Routing-Versuche wurden mit `malformed_geometry` abgelehnt, auch der letzte mit nur einem Halt. Das deutet auf einen Fehler bei uns hin, nicht auf das Gelände. `evaluateLLMRouteCandidateV1` (`backend/src/llmPlanning/llmFirstPlanningOrchestrator.js`) meldet jede unerwartete Exception und jede Ablehnung durch `validateResearchGuidedRoutePathV1` als `malformed_geometry`, die eigentliche Ursache ist daher nicht sichtbar. Es ist der einzige MTB-Fall. Die Ursache ist offen. Nächster Schritt: den konkreten Validierungsfehler diagnostizierbar machen (Code-Änderung, noch nicht gemacht).
- **uk-keswick-to-ambleside-bike**: Ein Halt lag 164 m bzw. 282 m vom Rad-Netz entfernt (`waypoint_snap_exceeded`, Grenze 150 m), dazu dreimal `access_evidence_conflict`, darunter einmal ganz ohne Halte.
- **it-bergamo-road-60**: Zwei Halte lagen 351 m und 272 m neben der Straße (`waypoint_snap_exceeded`), dazu `soft_distance_deviation` und eine zu hohe Doppelfahrt (`backtracking` 0,47 bei Grenze 0,45).

Noch nicht gemessen (6): be-oudenaarde-road-60, us-boulder-road-60, de-freiburg-gravel-45, nl-arnhem-gravel-50, uk-hathersage-gravel-40, us-fairfax-gravel-35.
