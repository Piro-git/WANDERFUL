# Route-Qualitäts-Messung – nach PR44 mit stop_free_loop

2 Anfragen, gestartet 2026-11-21T16:51:36.381Z.

| Kennzahl | Wert |
|---|---|
| Route geliefert | 100 % |
| davon von der App gewählt (Rückfall) | 0 % |
| davon „teilweise passend" | 0 % |
| Intent richtig verstanden | 100 % |
| Wunsch-Arten auf der Route | – |
| Pflichtwünsche auf der Route | – |
| Genannte Orte auf der Route | – |
| Abweichung Zieldistanz (Median) | 6 % |
| Abweichung Zieldauer (Median) | – |
| Straßenanteil (Median) | 60 % |
| Routen > 40 % Straße | 100 % |
| Doppelt gegangen (Median) | 12 % |
| Routen > 25 % doppelt | 0 % |
| Varianten pro Route | 0.5 |
| Planungszeit Median (s) | 68.3 |
| Planungszeit P90 (s) | 70.7 |
| KI-Aufrufe (Median) | 7.5 |
| Routing-Aufrufe (Median) | 2.5 |

## Rad

| Kennzahl | alle | touring |
|---|---|---|
| Geroutet / gemessen | 2/2 · 2 | 2/2 · 2 |
| Verkehrsreiche Straßentypen (Median) | 0 % | 0 % |
| Routen > 25 % verkehrsreich | 0 % | 0 % |
| Radwege und ruhige Straßentypen (Median) | 66 % | 66 % |
| Glatt asphaltiert (Median) | 91 % | 91 % |
| Unbefestigt (Median) | 3 % | 3 % |
| Lose/weich unbefestigt (Median) | 0 % | 0 % |
| Schieben/Treppen (Median) | 4 % | 4 % |
| Steilstes Stück ≥ 200 m (Median) | 4 % | 4 % |
| Abbiegungen pro km (Median) | 2.482 | 2.482 |
| Belag-Abdeckung (Median) | 94 % | 94 % |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- keine

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| nl-utrecht-touring-loop-40 | routed | 39.54 | 1 % | 46 % | 22 % | 0/0 | 0/0 | 3/3 | 72 |
| dk-copenhagen-touring-30 | routed | 33.12 | 10 % | 73 % | 2 % | 0/0 | 0/0 | 4/4 | 76 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.

## Findings (2026-11-21, production d8e5cfc, flags bike_stop_approach + stop_free_loop)

| Case | Before (PR #38 run) | After |
|---|---|---|
| nl-utrecht-touring-loop-40 | 40.16 km, repeat 36.6 %, 5 route calls, quality partial | 39.54 km, repeat 22.3 %, 3 route calls, quality complete |
| dk-copenhagen-touring-30 | 34.12 km, repeat 36.6 % | 33.12 km, repeat 2.3 % |

- Both routes still have 3 stops, so GraphHopper's round trip did not win; Utrecht's 3 route calls fit the circular stop order replacing the first ride.
- The summary does not show which call won in Copenhagen (2 route calls); the drop may come from the repair or from the model choosing other stops.
- Utrecht's quiet share fell from 77 % to 73 % and street share rose from 40 % to 46 %: within the repair's limits, but it is a trade.
- One run per case; model choices vary between runs.
