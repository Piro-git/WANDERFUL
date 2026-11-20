# Route-Qualitäts-Messung – Rad nach PR #34

2 Anfragen, gestartet 2026-11-20T08:34:57.446Z.

| Kennzahl | Wert |
|---|---|
| Route geliefert | 100 % |
| davon von der App gewählt (Rückfall) | 0 % |
| davon „teilweise passend" | 0 % |
| Intent richtig verstanden | 100 % |
| Wunsch-Arten auf der Route | – |
| Pflichtwünsche auf der Route | – |
| Genannte Orte auf der Route | – |
| Abweichung Zieldistanz (Median) | 8 % |
| Abweichung Zieldauer (Median) | – |
| Straßenanteil (Median) | 50 % |
| Routen > 40 % Straße | 50 % |
| Doppelt gegangen (Median) | 16 % |
| Routen > 25 % doppelt | 0 % |
| Varianten pro Route | 0 |
| Planungszeit Median (s) | 82.7 |
| Planungszeit P90 (s) | 97.5 |
| KI-Aufrufe (Median) | 8 |
| Routing-Aufrufe (Median) | 4 |

## Rad

| Kennzahl | alle | road | touring |
|---|---|---|---|
| Geroutet / gemessen | 2/2 · 2 | 1/1 · 1 | 1/1 · 1 |
| Verkehrsreiche Straßentypen (Median) | 1 % | 1 % | 1 % |
| Routen > 25 % verkehrsreich | 0 % | 0 % | 0 % |
| Radwege und ruhige Straßentypen (Median) | 70 % | 67 % | 73 % |
| Glatt asphaltiert (Median) | 88 % | 80 % | 96 % |
| Unbefestigt (Median) | 7 % | 12 % | 3 % |
| Lose/weich unbefestigt (Median) | 0 % | 0 % | 0 % |
| Schieben/Treppen (Median) | 0 % | 0 % | 1 % |
| Steilstes Stück ≥ 200 m (Median) | 10 % | 13 % | 8 % |
| Abbiegungen pro km (Median) | 2.099 | 2.299 | 1.898 |
| Belag-Abdeckung (Median) | 96 % | 92 % | 100 % |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- keine

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| de-muenster-touring-loop-50 | routed | 55.33 | 11 % | 39 % | 10 % | 0/0 | 0/0 | 4/4 | 73 |
| at-salzburg-road-70 | routed | 66.54 | 5 % | 61 % | 21 % | 0/0 | 0/0 | 3/3 | 102 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.

## Befund aus den Produktions-Logs (deployt `4e5178b`, mit `--client-feature bike_stop_approach`)

- Salzburg: Versuch 1 scheiterte an Stopps 297 m und 130 m neben dem Radnetz. Versuch 2 fuhr dieselben Stopps über ihre Netzpunkte an und wurde angenommen (66,5 km). Genau der neue Weg aus PR #34.
- Münster: Der Stopp 122 m neben dem Netz wurde über seinen Netzpunkt erreicht, aber eine Runde mit nur diesem Stopp fuhr hin und auf demselben Weg zurück (98 % doppelt). Danach ergänzte die KI weitere Stopps; die gelieferte Route (55,3 km, 10 % doppelt) entstand in späteren Versuchen.
- Am Vormittag (Lauf vor PR #34) scheiterten beide Fälle. Eine Messung pro Fall trennt das nicht sicher von Modell-Varianz.
