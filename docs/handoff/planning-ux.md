# Planung, Anpassen und Ausflüge: UX-Check und Plan

Stand 2026-12-30. Branch `codex/planning-ux-plan`, von `origin/main` (`95be9a6`). Nur Plan und Skizzen, kein App- oder Backend-Code.

Auftrag: Den Weg vom Wunsch zur Route prüfen und neu planen. Routen sollen sich von Hand und per Sprache anpassen lassen, Touren sollen in gemeinsamen Ausflügen liegen, Wetter und Packliste sollen dazugehören.

Skizzen: [mockups.png](../design/planning-ux/mockups.png), [mockups.html](../design/planning-ux/mockups.html). Strecken und Werte darin stammen aus echten Testplanungen ab Ilsenburg; Wetter, Personen und Packliste sind Beispiele.

Geprüft wurde der Code von `codex/hiking-routing-phase47` (`fde6bbc`), weil dort der neueste Stand der Wanderplanung liegt, dazu vorhandene Bildschirmfotos aus Testläufen vom 29. und 30. Dezember. Die App wurde für diesen Check nicht selbst gestartet. Textfeld-Blatt, Packliste und Wetterkacheln sind nur aus dem Code beurteilt.

## Befund

| # | Was auffällt | Wo |
|---|---|---|
| 1 | Vier Einstiege öffnen drei verschiedene Blätter. „Von hier starten“ fragt Aktivität, Länge und Wünsche ab. Das Suchfeld öffnet nur ein leeres Textfeld. | `HomeView`, `StartFromHereView`, `PromptComposerView`, `HomeExampleLocationView` |
| 2 | Routenart und Datum stehen auf der Startseite und sind in den Blättern nicht zu sehen. | `HomeView` |
| 3 | „Etwas anderes planen“ löscht die ganze Anfrage. „Anfrage ändern“ öffnet nur das Textfeld, die Auswahl aus „Von hier“ ist weg. | `PlannerViewModel.reset()`, `editRequest()` |
| 4 | Jeder Vorschlag hat eine eigene Karte mit demselben Ausschnitt. Die Strecken lassen sich nicht übereinander vergleichen. | `RouteSuggestionsView` |
| 5 | Eine fertige Route lässt sich nicht ändern. Der „Route copilot“ ist eine Attrappe und nur in Debug-Builds enthalten. | `RouteEditAIView`, `RouteEditViewModel` |
| 6 | Wetter, Packliste und Tageslicht stehen weit unten in der Detailseite. Das Datum lässt sich dort nur im Wetterblatt oder in der Lageprüfung ändern. | `RouteDetailView` |
| 7 | Routenwetter ist fertig, aber überall ausgeschaltet (`ROUTE_WEATHER_ENABLED = false`). | `Configuration/*.xcconfig` |
| 8 | Die Packliste hängt an der ID einer Route. Eine geänderte Route bekäme eine leere Liste. | `HikePreparation` |
| 9 | Gespeichertes ist eine flache Liste ohne Namen, Tage oder Gruppen und liegt nur auf dem Gerät. | `SavedRoutesView`, `SavedRouteStore` |

## Zielbild

Ein Bildschirm hat eine Aufgabe. Die Karte ist die Hauptsache. Die Anfrage bleibt die ganze Zeit ein änderbarer Entwurf.

1. **Start:** ein Feld, dazu „Von hier“ oder „Anderer Ort“. Darunter der nächste Ausflug.
2. **Planen:** ein Blatt für alle Einstiege. Freitext und Sprache füllen die Felder: Start, Runde/Strecke/Mehrtägig, km oder Stunden, Wünsche, Datum. Alles außer dem Start ist freiwillig.
3. **Vergleichen:** alle Vorschläge auf einer Karte, darunter Karten zum Wischen mit einem Satz Begründung aus geprüften Daten. Die Anfrage steht oben und bleibt änderbar.
4. **Anpassen:** Punkt ziehen, lange auf die Karte drücken oder sagen, was anders sein soll. Die bisherige Strecke bleibt gestrichelt sichtbar, der Unterschied steht in km, Zeit und Höhenmetern da. Rückgängig geht immer.
5. **Ausflug:** ersetzt „Gespeichert“. Tage, Touren, Vorschläge mit Stimmen, Treffpunkt, gemeinsame Packliste.
6. **Bereit machen:** Tagesablauf mit Wetter an den Stopps, daraus die Packliste mit Grund je Gegenstand.

## Technische Entscheidungen

**Anpassen**

- Neuer Backend-Endpunkt für Änderungen an einer vorhandenen Route. Er nutzt denselben Wanderanbieter wie die Planung. `/api/route` passt nicht, weil es immer GraphHopper nimmt.
- Die App schickt die feste Punktfolge plus eine Änderung: Punkt setzen, verschieben, entfernen, umdrehen. Unberührte Teile werden mit Punkten aus dem bisherigen Verlauf festgehalten. Eine abgeschlossene Änderung ist eine Routing-Anfrage. Beim Ziehen selbst wird nichts angefragt, erst beim Loslassen.
- Das Ergebnis ist immer eine vollständige, vom Server geprüfte Route. Die App setzt keine Geometrie selbst zusammen, sonst greift die Herkunftsprüfung von `TrailRoute` nicht mehr.
- „Kürzer“, „Weniger hoch“ und „Mehr Wald“ sind feste Befehle ohne KI. Freitext geht einmal durch die KI und liefert nur Änderungsbefehle, nie Geometrie. Unklare Orte führen zu einer Rückfrage.
- Klappt eine Änderung nicht, bleibt die alte Route stehen und die App sagt, warum.
- Eigenes Limit für Änderungen, getrennt vom Limit für neue Planungen. Das Kontingent des Routing-Anbieters teilen sich alle.

**Ausflüge**

- Ein Ausflug hat Titel, Tage, Touren je Tag, offene Vorschläge, Treffpunkt und Packliste. Gespeicherte Routen werden beim Update übernommen und gehen nicht verloren.
- Die Packliste zieht von der Route zum Ausflug um. Vorhandene Haken werden übernommen.
- Zuerst nur auf dem Gerät. Das Datenmodell bekommt gleich Mitglieder und Stimmen, damit das Teilen später keine zweite Umstellung braucht.
- Teilen über das eigene Backend und Sign in with Apple. Der Einladungslink öffnet im Browser eine Ansicht des Ausflugs, auch ohne App. Bearbeiten und Abstimmen geht nur angemeldet.
- Teilen braucht Tabellen für Ausflüge und Mitglieder, Zugriffsregeln, Löschen, widerrufbare Links sowie neue Datenschutztexte und App-Privacy-Angaben. Heute sagt die App, dass keine Routen auf dem Server liegen. Der Treffpunkt darf nicht in Link-Vorschauen stehen.

**Bereit machen**

- Ein Datum und eine Startzeit gelten für Wetter, Tageslicht und Packliste.
- WeatherKit einschalten, mit Quellenangabe von Apple. Liegt der Tag außerhalb der Vorhersage, steht das da, statt eines geratenen Werts.
- Hinweise wie „früher starten“ nennen immer die Vorhersage als Grund und versprechen keine Sicherheit.

## Stufen

| Stufe | Inhalt | Fertig, wenn |
|---|---|---|
| 0 | Offene Wanderplanung und App-Store-Stand nach `main` bringen | Ein gemeinsamer Stand liegt auf `main`; niemand sonst schreibt an `HomeView`, `RouteDetailView`, `PlannerViewModel` |
| 1 | Ein Planungsblatt, Anfrage bleibt erhalten, Vergleich auf einer Karte | Jeder Einstieg öffnet dasselbe Blatt; zurück von den Ergebnissen sind alle Angaben noch da; alle Vorschläge liegen auf einer Karte |
| 2 | Anpassen von Hand, mit festen Befehlen und per Freitext | Eine Tour mit drei Stopps lässt sich ändern, zurücknehmen, speichern und starten; unberührte Teile bleiben gleich; Fehler lassen die alte Route stehen |
| 3 | Bereit machen: Datum, Wetter, Tageslicht, Packliste | Eine Änderung der Startzeit ändert Wetter und Packliste sichtbar; die Haken bleiben nach einer Routenänderung |
| 4 | Ausflüge auf dem Gerät | Alte gespeicherte Routen sind da; mehrere Touren liegen in einem Ausflug mit Tagen |
| 5 | Gemeinsame Ausflüge | Zwei Personen planen am selben Ausflug; der Link funktioniert ohne App; Verlassen und Löschen entfernen die Daten |

Stufe 2 wird geteilt: erst Backend-Endpunkt mit Tests, dann Handbedienung, dann feste Befehle, dann Freitext.

Für jede Stufe gilt: große Schrift, VoiceOver und dunkler Modus gehören dazu. Alles, was durch Ziehen geht, geht auch über eine Stoppliste mit Tasten.

## Empfehlung

Stufen 1 und 2 vor dem Start, Stufe 3 danach als erstes Update, dann 4 und 5. WeatherKit kann schon mit Stufe 1 eingeschaltet werden, wenn der Test auf dem iPhone sauber ist.

Grund: Die Planung ist der erste Eindruck, und eine fast passende Route ohne Änderungsmöglichkeit ist eine Sackgasse. Gemeinsame Ausflüge brauchen Konten und neue Datenschutzangaben und sollten den Start nicht aufhalten.

## Offen für den Owner

1. Wartet der Start auf Stufe 1 und 2?
2. Gemeinsame Ausflüge über das eigene Backend mit Anmeldung?

## Nächster Schritt

Nach der Entscheidung und nach Stufe 0: neuer Branch von `main` für Stufe 1. Vor dem Bau die Skizzen 1 bis 3 als SwiftUI-Vorschau auf dem iPhone prüfen lassen.

## Prüfungen

Nur Dokumente geändert. Keine Builds oder Tests ausgeführt.
