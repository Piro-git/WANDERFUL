# Route-Qualitäts-Messung – Rad-Basislinie Teil 1

8 Anfragen, gestartet 2026-11-18T21:39:26.144Z.

| Kennzahl | Wert |
|---|---|
| Route geliefert | 88 % |
| davon von der App gewählt (Rückfall) | 0 % |
| davon „teilweise passend" | 86 % |
| Intent richtig verstanden | 100 % |
| Wunsch-Arten auf der Route | – |
| Pflichtwünsche auf der Route | 50 % |
| Genannte Orte auf der Route | 50 % |
| Abweichung Zieldistanz (Median) | 4 % |
| Abweichung Zieldauer (Median) | – |
| Straßenanteil (Median) | 61 % |
| Routen > 40 % Straße | 86 % |
| Doppelt gegangen (Median) | 8 % |
| Routen > 25 % doppelt | 29 % |
| Varianten pro Route | 0.14 |
| Planungszeit Median (s) | 64.6 |
| Planungszeit P90 (s) | 104.9 |
| KI-Aufrufe (Median) | 9 |
| Routing-Aufrufe (Median) | 4 |

## Rad

| Kennzahl | alle | gravel | road | touring |
|---|---|---|---|---|
| Geroutet / gemessen | 7/8 · 7 | 2/2 · 2 | 3/3 · 3 | 2/3 · 2 |
| Verkehrsreiche Straßentypen (Median) | 5 % | 6 % | 5 % | 2 % |
| Routen > 25 % verkehrsreich | 0 % | 0 % | 0 % | 0 % |
| Radwege und ruhige Straßentypen (Median) | 62 % | 78 % | 38 % | 64 % |
| Glatt asphaltiert (Median) | 68 % | 62 % | 65 % | 92 % |
| Unbefestigt (Median) | 12 % | 19 % | 12 % | 0 % |
| Lose/weich unbefestigt (Median) | 2 % | 6 % | 2 % | 0 % |
| Schieben/Treppen (Median) | 0 % | 0 % | 0 % | 0 % |
| Steilstes Stück ≥ 200 m (Median) | 13 % | 14 % | 14 % | 4 % |
| Abbiegungen pro km (Median) | 2.149 | 3.22 | 2.149 | 2.07 |
| Belag-Abdeckung (Median) | 77 % | 82 % | 76 % | 94 % |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- plan_failed:research_budget_exhausted: 1

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| nl-utrecht-touring-loop-40 | routed | 38.41 | 4 % | 49 % | 36 % | 0/0 | 0/0 | 3/3 | 86 |
| de-muenster-touring-loop-50 | plan_failed (research_budget_exhausted) | – | – | – | – | – | – | 4/4 | 52 |
| de-dresden-pirna-elbe | routed | 24.19 | – | 49 % | 1 % | 0/0 | 0/0 | 2/2 | 66 |
| es-girona-road-80 | routed | 66.91 | 16 % | 61 % | 8 % | 0/0 | 0/0 | 3/3 | 91 |
| at-salzburg-road-70 | routed | 70.65 | 1 % | 83 % | 4 % | 0/0 | 0/0 | 3/3 | 109 |
| uk-guildford-box-hill-road | routed | 52.13 | 4 % | 73 % | 15 % | 0/0 | 1/2 | 4/4 | 64 |
| de-potsdam-gravel-60 | routed | 68.1 | 14 % | 38 % | 36 % | 0/0 | 0/0 | 3/3 | 67 |
| es-girona-banyoles-gravel | routed | 23.3 | – | 61 % | 0 % | 0/0 | 0/0 | 2/2 | 71 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.
