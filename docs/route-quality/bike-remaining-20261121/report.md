# Route-Qualitäts-Messung – restliche Radfälle nach PR49

6 Anfragen, gestartet 2026-11-21T17:43:08.180Z.

| Kennzahl | Wert |
|---|---|
| Route geliefert | 83 % |
| davon von der App gewählt (Rückfall) | 0 % |
| davon „teilweise passend" | 0 % |
| Intent richtig verstanden | 100 % |
| Wunsch-Arten auf der Route | – |
| Pflichtwünsche auf der Route | – |
| Genannte Orte auf der Route | – |
| Abweichung Zieldistanz (Median) | 9 % |
| Abweichung Zieldauer (Median) | – |
| Straßenanteil (Median) | 51 % |
| Routen > 40 % Straße | 60 % |
| Doppelt gegangen (Median) | 9 % |
| Routen > 25 % doppelt | 20 % |
| Varianten pro Route | 0 |
| Planungszeit Median (s) | 75.6 |
| Planungszeit P90 (s) | 88.4 |
| KI-Aufrufe (Median) | 9 |
| Routing-Aufrufe (Median) | 5 |

## Rad

| Kennzahl | alle | gravel | road |
|---|---|---|---|
| Geroutet / gemessen | 5/6 · 5 | 3/4 · 3 | 2/2 · 2 |
| Verkehrsreiche Straßentypen (Median) | 9 % | 7 % | 9 % |
| Routen > 25 % verkehrsreich | 0 % | 0 % | 0 % |
| Radwege und ruhige Straßentypen (Median) | 70 % | 70 % | 55 % |
| Glatt asphaltiert (Median) | 73 % | 81 % | 70 % |
| Unbefestigt (Median) | 7 % | 7 % | 10 % |
| Lose/weich unbefestigt (Median) | 0 % | 0 % | 0 % |
| Schieben/Treppen (Median) | 0 % | 0 % | 1 % |
| Steilstes Stück ≥ 200 m (Median) | 11 % | 16 % | 9 % |
| Abbiegungen pro km (Median) | 1.79 | 1.103 | 1.889 |
| Belag-Abdeckung (Median) | 86 % | 97 % | 82 % |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- plan_failed:research_unavailable: 1

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| be-oudenaarde-road-60 | routed | 49.15 | 18 % | 83 % | 9 % | 0/0 | 0/0 | 3/3 | 93 |
| us-boulder-road-60 | routed | 57.35 | 4 % | 32 % | 15 % | 0/0 | 0/0 | 3/3 | 81 |
| de-freiburg-gravel-45 | routed | 51.89 | 15 % | 51 % | 7 % | 0/0 | 0/0 | 3/3 | 82 |
| nl-arnhem-gravel-50 | routed | 54.4 | 9 % | 18 % | 27 % | 0/0 | 0/0 | 3/3 | 79 |
| uk-hathersage-gravel-40 | routed | 43.29 | 8 % | 92 % | 7 % | 0/0 | 0/0 | 3/3 | 77 |
| us-fairfax-gravel-35 | plan_failed (research_unavailable) | – | – | – | – | – | – | 3/3 | 21 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.

## Findings (2026-11-21, flags bike_stop_approach + stop_free_loop)

| Case | Result | km | Repeat | Stops | Quiet | Paved | Unpaved |
|---|---|---|---|---|---|---|---|
| be-oudenaarde-road-60 | routed | 49.15 (−18 %) | 8.8 % | 3 | 36 % | 73 % | 0 % |
| us-boulder-road-60 | routed | 57.35 | 14.7 % | 3 | 75 % | 67 % | 19 % |
| de-freiburg-gravel-45 | routed | 51.89 (+15 %) | 7.1 % | 2 | 70 % | 92 % | 5 % |
| nl-arnhem-gravel-50 | routed | 54.40 | 26.8 % | 3 | 89 % | 81 % | 17 % |
| uk-hathersage-gravel-40 | routed | 43.29 | 7.2 % | 2 | 14 % | 73 % | 7 % |
| us-fairfax-gravel-35 | research_unavailable | – | – | – | – | – | – |

- Fairfax never routed: Gemini rejected the web page read (`web_generate_read_http`, HTTP 400 INVALID_ARGUMENT, 3 URLs).
- The gravel loops are mostly paved (Freiburg 92 %, Arnhem 81 %); Hathersage has only 14 % quiet ways.
- Oudenaarde is 18 % short of 60 km.

## Harz MTB loop (rerun with PR #50 diagnostics)

Still `research_no_acceptable_route`. Attempts 3 and 4 were rejected as `malformed_geometry` with
`geometryCause: path_instruction_text_untrimmed`: GraphHopper padded an instruction text with spaces,
and the route validator rejects padded text. Fixed by trimming instruction text and street names in the
GraphHopper adapter.
