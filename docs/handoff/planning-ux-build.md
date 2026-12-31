# Planen, Anpassen, Ausflüge und eigener Buddy: Umsetzung

- Branch: `codex/planning-ux-build`
- Status: fertig gebaut, als Entwurf zur Abnahme. Nicht in `main`, nichts veröffentlicht, keine Datenbank geändert.
- Zuletzt bearbeitet: lokal
- Ziel: Der freigegebene Entwurf aus [planning-ux.md](planning-ux.md) und der neue Buddy aus [mascot-refresh.md](mascot-refresh.md) sind die echten Bildschirme der App.

Der Branch baut auf Ständen auf, die noch nicht in `main` liegen: `codex/app-store-v1-routing`, `codex/app-store-v1-readiness`, `codex/hiking-routing-phase47`, `codex/mascot-refresh` und `codex/planning-ux-plan`. Er enthält sie vollständig. Diese Branches bitte nicht einzeln danach zusammenführen, sondern vorher oder zusammen mit diesem.

## Was gebaut ist

| Schritt | Was neu ist | Wo |
|---|---|---|
| Start | Buddy fragt, ein Feld mit „Von hier“ und „Anderer Ort“, fertige Routen, nächster Ausflug, zuletzt gespeichert, Ideen | `TrailMind/Views/Home` |
| Planen | Ein Blatt für alle Einstiege. Der Wunsch ist ein Satz, jedes Wort lässt sich antippen; Schreiben und Sprechen ändern denselben Entwurf | `PlanSheetView`, `PlanEditors`, `Models/PlanDraft`, `Models/PlanSentence` |
| Warten | Buddy läuft los und nennt den echten Arbeitsschritt | `Views/Planning/PlanningWaitView` |
| Vergleichen | Alle Routen auf einer Karte, Buddy läuft die gewählte einmal ab. Fotos, Highlights und Hinweise im hochgezogenen Blatt | `Views/Planning/Compare` |
| Route | Aussehen unverändert: Fotos, Highlights, Steigung, Untergründe, Übernachtung, Hinweise. Neu sind „Anpassen“, „In Ausflug“ und „Bereit machen“ | `Views/Route/RouteDetail*` |
| Anpassen | Punkt ziehen, Karte gedrückt halten, Stoppliste, feste Befehle oder ein Satz. Rückgängig und Wiederholen | `Views/Route/Editor`, `backend/src/routeEditing`, `POST /api/edit-route` |
| Ausflug | Ersetzt „Gespeichert“: Tage, Touren, Vorschläge mit Stimmen, Personen, Treffpunkt, Mitbringliste. Alte gespeicherte Routen bleiben | `Views/Outings`, `Models/Outing*` |
| Bereit machen | Die Tour ist ein Balken im Tag. Wetter, Tageslicht, Buddys Kleidung und Packliste folgen ihm | `Views/Preparation` |
| Onboarding | Eigener Buddy zum Aussuchen, später im Profil änderbar | `Views/Onboarding`, `Views/Buddy` |
| Gemeinsame Ausflüge | Einladungslink, freigehaltene Plätze, Abstimmen und Mitbringen mit der eigenen App. **Ausgeschaltet** | `SharedOutingsModel`, `backend/src/outings`, `wanderful-landing-trail-buddy/ausflug.html` |

## Regeln, die beim Weiterbauen gelten

- Eine geänderte Route kommt immer vollständig vom Routing-Dienst. Die App setzt keine Wege zusammen, die KI liefert nur Befehle aus einer festen Liste.
- Marker auf einer SwiftUI-Karte bringen ihre Umgebung selbst mit (`.environment(theme)`). MapKit misst sie manchmal, bevor die Karte ihre Umgebung weitergegeben hat; ohne diese Zeile stürzt die App dort ab.
- Die Einwilligung zur Online-Planung hat Version 4, weil das Anpassen Verlauf, Stopps und Worte sendet. Wer Version 3 erlaubt hat, wird einmal neu gefragt.
- Gestaltung: Gelb nur für die eine Hauptaktion, Grün für Auswahl, Orange nur für das, was sich ändert. Glas nur für schwebende Knöpfe und die Tableiste. Bewegung entfällt bei „Bewegung reduzieren“.
- Auf Englisch heißt ein Ausflug „trip“, im Code `Outing`.

## Prüfungen

Alles lokal, am 30.12.2026, mit `origin/main` (95be9a6) im Branch. Aufnahmen: [app-1.jpg](../design/planning-ux/app-1.jpg), [app-2.jpg](../design/planning-ux/app-2.jpg).

| Prüfung | Ergebnis |
|---|---|
| App, Debug und Release für den Simulator | gebaut, ohne neue Warnungen |
| Alle UI-Tests, iPhone 17 Pro, iOS 26.5 | 125 von 125 bestanden. Die 18 `TrailMindStagingProofUITests` brauchen ihren eigenen Runner und laufen hier nicht; sie sind unverändert |
| Bedienungshilfen | Apples Prüfung über 22 neue Bildschirme bestanden; größte Schrift, hell und dunkel angesehen |
| Kleines iPhone (SE 3) | Ausflüge, geteilte Ausflüge, Bereit machen, Anpassen, Buddy, Bedienungshilfen und die wichtigsten Hauptwege bestanden, nicht alle UI-Tests |
| Unit-Tests | 1418, davon 4 übersprungen und 4 rot: 3 StoreKit-Tests (Fehler des Simulators 26.5, siehe [ui-test-baseline.md](ui-test-baseline.md)) und 1 Schlüsselbund-Test, der nur in einem signierten Build läuft (dort 8 von 8 grün) |
| Backend, Node 22 | `npm run build` ok; `npm test` 2930 Tests, 0 rot, 20 übersprungen |
| Routen-Abnahme und Konfiguration | `routeAcceptance` 10 von 10; `configure-research-app --check` ok |
| Release-Prüfer | 91 Fälle bestanden |
| Website | `make_site.py` erzeugt den eingecheckten Stand; `check_site.py` ok |
| Bestand | Bilder, Highlights, Packliste, Wetter, Steigung, Untergründe, Übernachtung, GPX, 3D-Vorschau, Offline-Karten und Route Guidance vor und nach dem Umbau verglichen: nichts fehlt |

### Nach dem ersten Handytest (31.12.2026)

Lange Wünsche endeten in der Frage nach dem Start, obwohl „in meiner Nähe“ darin stand. Geändert:

- „In meiner Nähe“, „von hier“ und Ähnliches ohne Ort startet am Standort des Telefons. Ein genannter Ort oder ein Gebiet geht immer vor (`PlannerViewModel.startingNearby`).
- Die Frage nach dem Start hat einen Knopf „Von hier“. Scheitert der Standort, bleibt der Wunsch unverändert und der Knopf stehen. Beim ersten Mal wartet die App bis zu 60 Sekunden auf die Freigabe.
- Die Planung bekommt den Ortsnamen statt „Mein Standort“.
- Wer nur eine Zeit nennt, liest über der Karte und in „Deine Anfrage“ die Zeit und nicht mehr die daraus geschätzte Strecke.
- 23 Fehlertexte, die bisher auf Deutsch englisch erschienen, sind übersetzt.
- Die Karte im Vergleich passt die Route neu ein, wenn die untere Karte höher wird.

Im Simulator mit echtem Planer: fünf lange Wünsche rund um Ilsenburg, vier ergaben eine Route. Einer endete mit `research_no_acceptable_route`, weil die Versuche des Planers aufgebraucht waren; derselbe Wunsch klappte davor. Der zweite Routendienst, der dann einspringt, hat im Testaufbau keinen Schlüssel.

## Nicht geprüft

- Auf einem echten iPhone installiert (31.12.2026, signierter Debug-Build). Gesten auf der Karte, Haptik, VoiceOver mit Ton, WeatherKit und Sign in with Apple sind dort noch nicht abgenommen.
- Nach dem neuen App-Symbol wurde nur der Geräte-Build wiederholt, nicht die Tests; geändert sind nur Bilddateien.
- Gemeinsame Ausflüge nur gegen Testdaten und eine lokale Datenbank, nie zwischen zwei Geräten.
- Anpassen mit echtem Routing-Dienst und echter KI wurde lokal ausprobiert, nicht über den öffentlichen Server.

## Offen für den Owner

1. Gemeinsame Ausflüge einschalten: braucht die Anmeldung mit Apple in Produktion, `api.getwanderful.app` und eine Änderung an der Datenbank. Die Schritte stehen in [shared-outings.md](../../backend/docs/shared-outings.md).
2. Die Datenschutzseite nennt GraphHopper als Wegdienst. Wandern läuft auf diesem Stand über openrouteservice, sobald es eingeschaltet wird. Der Text dazu gehört zur Entscheidung über den Anbieter und ist hier nicht geändert.
3. Website mit neuem Buddy live schalten: PR #152 zusammenführen.

Entschieden am 31.12.2026: Der Start wartet auf diesen Stand. Er bringt die Wanderplanung bis Phase 47 mit. App-Symbol, Website und Filme bekommen den neuen Buddy:

| Wo | Stand |
|---|---|
| App-Symbol | in diesem Branch, hell, dunkel und getönt ([app-icon](../design/app-icon/README.md)) |
| Website | `codex/site-new-buddy`, PR #152 |
| Launch-Film | `codex/launch-video`, PR #136 |

Der Launch-Film zeigt nachgezeichnete App-Bildschirme aus der Zeit vor diesem Umbau. Vor der Veröffentlichung an die neuen Bildschirme anpassen.

## Nächster Schritt

Auf dem iPhone abnehmen. Danach die Vorgänger-Branches und diesen Stand gemeinsam nach `main` bringen; eine Zusammenführung geht sofort live.

## Weiterarbeiten

Branch holen, letzten Commit ansehen, diese Datei und `AGENTS.md` lesen. Bildschirme einzeln öffnen: Debug-Build mit `--trailmind-ui-testing --trailmind-ui-scenario core --trailbuddy-review-screen <name>`, die Namen stehen in `TrailMind/Testing/TrailBuddyReviewView.swift`.
