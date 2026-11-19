# Route-Qualitäts-Messung – Rad nach Phase 1+2

8 Anfragen, gestartet 2026-11-19T21:52:46.490Z.

| Kennzahl | Wert | Δ zur Basis |
|---|---|---|
| Route geliefert | 63 % | -25 % |
| davon von der App gewählt (Rückfall) | 0 % | 0 % |
| davon „teilweise passend" | 20 % | -66 % |
| Intent richtig verstanden | 100 % | 0 % |
| Wunsch-Arten auf der Route | – |  |
| Pflichtwünsche auf der Route | 50 % | 0 % |
| Genannte Orte auf der Route | 50 % | 0 % |
| Abweichung Zieldistanz (Median) | 13 % | +9 % |
| Abweichung Zieldauer (Median) | – |  |
| Straßenanteil (Median) | 58 % | -2 % |
| Routen > 40 % Straße | 60 % | -26 % |
| Doppelt gegangen (Median) | 15 % | +8 % |
| Routen > 25 % doppelt | 20 % | -9 % |
| Varianten pro Route | 0.2 | +0.06 |
| Planungszeit Median (s) | 64.4 | -0.2 |
| Planungszeit P90 (s) | 78.6 | -26.3 |
| KI-Aufrufe (Median) | 9 | 0 |
| Routing-Aufrufe (Median) | 3 | -1 |

## Rad

| Kennzahl | alle | gravel | road | touring |
|---|---|---|---|---|
| Geroutet / gemessen | 5/8 · 5 | 2/2 · 2 | 2/3 · 2 | 1/3 · 1 |
| Verkehrsreiche Straßentypen (Median) | 4 % | 6 % | 5 % | 0 % |
| Routen > 25 % verkehrsreich | 0 % | 0 % | 0 % | 0 % |
| Radwege und ruhige Straßentypen (Median) | 72 % | 78 % | 42 % | 97 % |
| Glatt asphaltiert (Median) | 65 % | 62 % | 49 % | 97 % |
| Unbefestigt (Median) | 13 % | 19 % | 15 % | 0 % |
| Lose/weich unbefestigt (Median) | 2 % | 6 % | 3 % | 0 % |
| Schieben/Treppen (Median) | 0 % | 1 % | 0 % | 0 % |
| Steilstes Stück ≥ 200 m (Median) | 13 % | 14 % | 13 % | 2 % |
| Abbiegungen pro km (Median) | 2.149 | 3.22 | 2.111 | 1.15 |
| Belag-Abdeckung (Median) | 76 % | 82 % | 64 % | 100 % |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- plan_failed:research_no_acceptable_route: 3

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| nl-utrecht-touring-loop-40 | plan_failed (research_no_acceptable_route) | – | – | – | – | – | – | 3/3 | 53 |
| de-muenster-touring-loop-50 | plan_failed (research_no_acceptable_route) | – | – | – | – | – | – | 4/4 | 66 |
| de-dresden-pirna-elbe | routed | 22.61 | – | 22 % | 0 % | 0/0 | 0/0 | 2/2 | 80 |
| es-girona-road-80 | routed | 69.43 | 13 % | 58 % | 21 % | 0/0 | 0/0 | 3/3 | 84 |
| at-salzburg-road-70 | plan_failed (research_no_acceptable_route) | – | – | – | – | – | – | 3/3 | 55 |
| uk-guildford-box-hill-road | routed | 52.13 | 4 % | 73 % | 15 % | 0/0 | 1/2 | 4/4 | 62 |
| de-potsdam-gravel-60 | routed | 68.1 | 14 % | 38 % | 36 % | 0/0 | 0/0 | 3/3 | 75 |
| es-girona-banyoles-gravel | routed | 23.3 | – | 61 % | 0 % | 0/0 | 0/0 | 2/2 | 74 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.
