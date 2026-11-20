# Route-Qualitäts-Messung – Rad nach PR #33

3 Anfragen, gestartet 2026-11-20T07:17:10.019Z.

| Kennzahl | Wert |
|---|---|
| Route geliefert | 0 % |
| davon von der App gewählt (Rückfall) | – |
| davon „teilweise passend" | – |
| Intent richtig verstanden | 100 % |
| Wunsch-Arten auf der Route | – |
| Pflichtwünsche auf der Route | – |
| Genannte Orte auf der Route | – |
| Abweichung Zieldistanz (Median) | – |
| Abweichung Zieldauer (Median) | – |
| Straßenanteil (Median) | – |
| Routen > 40 % Straße | – |
| Doppelt gegangen (Median) | – |
| Routen > 25 % doppelt | – |
| Varianten pro Route | – |
| Planungszeit Median (s) | 59.7 |
| Planungszeit P90 (s) | 70.3 |
| KI-Aufrufe (Median) | – |
| Routing-Aufrufe (Median) | – |

## Rad

| Kennzahl | alle | road | touring |
|---|---|---|---|
| Geroutet / gemessen | 0/3 · 0 | 0/1 · 0 | 0/2 · 0 |
| Verkehrsreiche Straßentypen (Median) | – | – | – |
| Routen > 25 % verkehrsreich | – | – | – |
| Radwege und ruhige Straßentypen (Median) | – | – | – |
| Glatt asphaltiert (Median) | – | – | – |
| Unbefestigt (Median) | – | – | – |
| Lose/weich unbefestigt (Median) | – | – | – |
| Schieben/Treppen (Median) | – | – | – |
| Steilstes Stück ≥ 200 m (Median) | – | – | – |
| Abbiegungen pro km (Median) | – | – | – |
| Belag-Abdeckung (Median) | – | – | – |

Straßentypen und Belag stammen aus OpenStreetMap über GraphHopper. Sie beschreiben den kartierten Weg, nicht das Verkehrsaufkommen. Fehlende Path Details bleiben „–".

## Fehlschläge

- plan_failed:research_budget_exhausted: 1
- plan_failed:timed_out: 1
- plan_failed:research_unavailable: 1

## Pro Anfrage

| Fall | Ergebnis | km | Ziel-Abw. | Straße | doppelt | Wünsche | Pflicht | Intent | Zeit (s) |
|---|---|---|---|---|---|---|---|---|---|
| nl-utrecht-touring-loop-40 | plan_failed (research_budget_exhausted) | – | – | – | – | – | – | 3/3 | 64 |
| de-muenster-touring-loop-50 | plan_failed (timed_out) | – | – | – | – | – | – | 4/4 | 75 |
| at-salzburg-road-70 | plan_failed (research_unavailable) | – | – | – | – | – | – | 3/3 | 65 |

Alle Werte sind GraphHopper-Messungen oder Zustände der Wunsch-Prüfung. Sie sagen nichts über Aussicht, Zugang oder Sicherheit.

## Befund aus den Produktions-Logs (deployt `9ecd4b9`)

- Utrecht: `research_budget_exhausted` – die KI hat ihre 3 Ortsauflösungen verbraucht, bevor eine Route gerechnet wurde.
- Münster: Der einzige Stopp lag 139 m vom Radnetz entfernt. Eine Runde braucht mindestens 2 Stopps, darum greift das Weglassen aus PR #33 nicht; danach lief die Planung in den Zeit-Timeout.
- Salzburg: erst 3 Stopps 139–249 m vom Radnetz, dann 2 Stopps 531 m entfernt; die KI hat aufgegeben (`model_did_not_finish_route`).

Gemeinsame Ursache bleibt: Die KI wählt Ziele (POIs), deren Koordinate mehr als 100 m vom fahrbaren Netz liegt. Weglassen allein hilft bei Runden mit nur einem Stopp nicht. Eine Messung pro Fall trennt das nicht von Modell-Varianz.
