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

### Nach dem zweiten Handytest (31.12.2026): Die App plant, nicht der Mensch

Rückmeldung: Die Art der Tour war versteckt, „Lieber antippen“ wirkte fehlerhaft, „Sächsische Schweiz“ wurde nicht erkannt, und für eine Tour über mehrere Tage musste man Start und Ziel selbst kennen.

| Vorher | Jetzt |
|---|---|
| Runde, Strecke, Mehrtagestour hinter einem Wort | Drei Kacheln, immer oben im Planungsblatt (`PlanKindPicker`) |
| Nichts gewählt: unklar, was gilt | Die eigenen Worte werden sofort gelesen, die passende Kachel leuchtet auf, Tage lassen sich gleich ändern (`Models/PlanWords`) |
| „Lieber antippen“ unten, verlor Text | Schalter oben neben dem Schließen-Knopf. Was kein Wort im Satz sagen kann, bleibt als eigener Text erhalten |
| „Anderer Ort“ | „Region oder Ort“. Ein Gebiet genügt, Wanderful schlägt den Start vor |
| Ziel war Pflicht | „Ziel offen“: Wanderful schlägt es vor. Eigene Vorschläge fragt die App nie zurück (`settleSuggestion`) |
| Jeder Tag eines Ausflugs begann bei null | Ein Ausflug hat ein Gebiet. „Ganze Tour planen“ legt Start, Tagesziele und Ziel fest. Tag für Tag geht es dort weiter, wo der letzte Tag endete, und nicht zurück (`Models/OutingPlan`) |
| Ergebnis zeigte nur Summen | Start und Ziel stehen in der Zeile darunter, die Tage mit Länge und Anstieg im hochgezogenen Blatt und im Ausflug (`TripStages`) |

Zwei Ursachen lagen tiefer. „Sächsische Schweiz“, „New Mexico“ und „Northern Ireland“ wurden als Land gelesen, deshalb suchte die App in der falschen Gegend. Und „nicht zurück nach Wehlen“ wurde als Ziel Wehlen gelesen.

Im Server ist nur der Sprachschritt geändert (`backend/src/parseIntent.js`): Er schlägt auch dann ein Ziel vor, wenn der Start feststeht, und liest „als Strecke“ oder „mit offenem Ziel“ nie als Runde. Bis das live ist, fragt eine App von diesem Branch bei offenem Ziel nach dem Zielort.

Mit echtem Planer im Simulator geprüft, je ohne eine einzige Rückfrage: drei Tage Sächsische Schweiz auf einmal (Stadt Wehlen bis Schmilka, 48,2 km) und Tag für Tag (Kurort Rathen bis Wehlen, weiter bis Königstein).

### Der Weg durch eine Tour über mehrere Tage (1. und 2. Januar 2027)

Auftrag des Owners: alles umsetzen, was am Ablauf noch fehlte.

| Vorher | Jetzt |
|---|---|
| Mehrtagestouren ließen sich nicht anpassen | Dieselbe Karte wie bei Tagestouren, dazu Tage und Nächte. Ein Mond markiert jedes Tagesende: ziehen, antippen oder sagen („Tag 2 soll kürzer sein“, „Tag 1 soll in Altendorf enden“) |
| Das Tagesziel war nicht änderbar | Andere Orte auf dem Weg mit den neuen Tageslängen stehen zur Wahl (`DayEndSheet`), im Ergebnis, im Ausflug, auf der Routenseite und im Anpassen. Liegt der Ort am Weg, bleibt die Route, wie sie ist (`TrailRoute.endingDay`) |
| „Übernachten“ war nur eine Zahl | Unterkünfte am Tagesziel mit Namen, Art, Entfernung und, wo eingetragen, Website und Telefon. Ob Betten frei sind, prüft niemand, und das steht dort |
| „Bereit machen“ kannte keine Tage | Jeder Tag hat Wetter, Tageslicht, Ankunft und Balken. Eine Packliste für alle Tage, nach dem längsten und dem schlechtesten Tag (`ReadyView`, `ReadyDays`) |
| Navigation nur für die ganze Tour | „Tag 2 starten“. Jeder Tag ist eine eigene geprüfte Route mit eigenen Abbiegehinweisen (`Models/TourDays`). Ohne Datum fragt die App, welcher Tag dran ist. Offline gespeichert wird weiter die ganze Tour |
| „Nehmen“ speicherte nichts | „Nehmen“ speichert. Noch einmal genommen ersetzt es die gespeicherte Fassung und behält ihr Datum (`AppModel.keep`) |
| „Route starten“ auch Wochen vorher | Bis zum Tag der Tour heißt der Hauptknopf „Bereit machen“, am Tag selbst „Route starten“ oder „Tag 2 starten“ (`TourMoment`). Vorher losgehen bleibt möglich |
| Die Routenseite hieß „Wandern · Mehrtägige Tour · Pirna · 37,8 km“ | Sie heißt wie im Vergleich: „Schloss Sonnenstein und Bastei“ |

Regeln dazu:

- Eine Nacht ist ein Punkt der Route (`kind: night`), den der Server nie auslässt und zwischen den Nachbarnächten hält. Tage unter 1 km gibt es nicht.
- Länge und Anstieg eines Tages sind sein Anteil an den gemessenen Werten der Tour; die Gehzeit wird nach der üblichen Regel (4 km, 300 m hoch oder 500 m runter pro Stunde) auf die Tage verteilt. Zusammen ergeben sie wieder die Tour.
- Der Server liefert Tagesziele mit `alongMeters`, `stays` und `options` in `stageTowns`. Alte Apps überlesen die neuen Felder, diese App kommt auch ohne sie aus.
- App und Server prüfen dieselben zwei Dateien: `TrailMindTests/Fixtures/route-edit-contract.json` und `route-edit-days-contract.json`. Neu erzeugen mit `UPDATE_ROUTE_EDIT_CONTRACT=1 node --test test/routeEditing.test.js` in `backend/`.

Aufnahmen mit echtem Planer: [app-3.jpg](../design/planning-ux/app-3.jpg). Im Simulator geprüft (2. Januar): drei Tage Sächsische Schweiz ohne Rückfrage, Tag 2 mit einem Satz von 12,2 auf 10,3 km gekürzt (3 Sekunden), 22 Unterkünfte in Kurort Rathen, Bereit machen für jeden Tag.

Prüfungen zu diesem Stand, lokal am 2. Januar 2027, mit `origin/main` (731276f) im Branch:

| Prüfung | Ergebnis |
|---|---|
| App, Debug und Release für den Simulator | gebaut |
| Alle UI-Tests, iPhone 17 Pro, iOS 26.5 | 134 von 134 bestanden. Beim ersten Durchgang waren 3 rot, weil sie das alte Verhalten erwarteten (Unterkünfte in der Tageszeile, „ab Ilsenburg“ statt „in der Region Ilsenburg“, nach „Nehmen“ noch nicht gespeichert); die Erwartung ist angepasst, die Wiederholung grün. Die 18 `TrailMindStagingProofUITests` laufen hier nicht |
| UI-Test nur im Release-Bau (`testReleaseProfileShowsPublicLinks`) | bestanden. Die Unit-Tests lassen sich im Release nicht bauen, deshalb mit `ENABLE_TESTABILITY=YES "EXCLUDED_SOURCE_FILE_NAMES=*/TrailMindTests/*"` |
| Unit-Tests | 1462, davon 4 übersprungen und 4 rot: dieselben wie am 30.12. (3 StoreKit, 1 Schlüsselbund) |
| Backend, Node 22 | `npm run build` ok; `npm test` 2944 Tests, 20 übersprungen, 1 rot (siehe unten) |
| Routen-Abnahme, Konfiguration, Website | `routeAcceptance` 10 von 10; `configure-research-app --check` ok; `check_site.py` ok |

Der rote Backend-Test ist `ownerPhoneAcceptance.test.js`. `scripts/owner-phone-provider-budget.js` sperrt den Abnahmemodus des älteren Testservers (`start-owner-phone-test.js`) absichtlich ab dem 1. Januar 2027, bis jemand die Preise der Anbieter neu geprüft hat. App und Produktion benutzen das Skript nicht. Beide Dateien sind hier wie in `main`, dort ist der Test seit Neujahr genauso rot. Nicht geändert, weil es eine Entscheidung des Owners ist.

### Dritter Handytest (2. Januar 2027)

Drei Planungen und „Kürzer“ haben geklappt. Eine Änderung per Satz endete mit einem Fehler: Der Server wartete nur 4 Sekunden auf die KI, weil der allgemeine Grenzwert der Planung auch hier galt. Jetzt sind es 12 Sekunden (`READING_MS` in `backend/src/routeEditing/words.js`), die App wartet ohnehin bis zu 80. Backend danach: `npm test` 2945 Tests, 20 übersprungen, derselbe eine rot wie oben.

### Vergleich und Anpassen nach dem dritten Handytest (2. Januar 2027)

Rückmeldung des Owners mit Bild: Die Karte soll sich nach unten wegwischen lassen, zwei Routen untereinander verwirren, „Nur nach Kartendaten geplant“ klingt nach einem Fehler, „ein Tag kürzer“ ging nicht, das Anpassen wirkt unfertig.

| Thema | Jetzt |
|---|---|
| Fläche über der Karte | `PullUpPanel` kennt drei Höhen: eine Zeile, erster Teil, alles. Im Vergleich und beim Anpassen gleich. Der Ausschnitt passt sich an, außer der Mensch hat die Karte selbst verschoben. |
| Welche Route? | Oben stehen die Vorschläge als Kacheln, die gewählte trägt einen Haken. Alles darunter gehört nur zu ihr. Die zweite Liste ist weg. |
| Andere Route auf der Karte | Nur noch dort, wo sie anders läuft, mit ihrer Länge. Vorher lag sie blass über derselben Strecke und sah aus wie ein doppelter Weg. |
| Kartendaten | Keine Warnung mehr. Am Ende steht ruhig, woher Weg und Orte kommen und dass Öffnungszeiten nicht nachgesehen wurden (`RouteOriginNote`). |
| Anpassen | Buddy fragt und antwortet in der Fläche, mit der gemessenen Zahl („Jetzt 41,1 km statt 45,6 km.“). Jeder Tag hat − und +. Neuer Knopf „Tag weniger“. |
| „Ein Tag kürzer“ | Neuer Befehl `fewer_days`. Bis 20 km am Tag (Runden bis 28) bleibt der Weg und wird neu geteilt, sonst endet die Tour am letzten Übernachtungsort. „Mach einen Tag kürzer“ ohne Zahl kürzt den längsten Tag. |

Zwei Fehler, die schon im Stand auf dem iPhone steckten und die Tests nicht sahen:

- Karte und Kacheln sprachen von verschiedenen Nummern: Ein Vorschlag hat eine eigene `id`, die Karte suchte nach `route.id`. Bei echten Planungen blieb die Karte deshalb immer bei der ersten Route, egal welche Kachel gewählt war. Jetzt gilt überall `route.id`, und die Beispiele im Test haben wie in echt zwei verschiedene Nummern.
- Beim Anpassen lagen die unsichtbaren Griffe und jeder gehaltene Punkt um die Höhe des oberen Rands daneben (im Simulator 116 Punkte gemessen, im Stand davor war der Rand 100). `MapProxy.convert` zieht bei einem benannten Koordinatenraum den Rand doppelt ab. Mit `.local` stimmt es. Ein UI-Test prüft, dass die Griffe zwischen Leiste und Fläche liegen.

Reihenfolge: Das Backend mit `fewer_days` muss vor dieser App live sein.

Prüfungen am 2. Januar:

| Was | Ergebnis |
|---|---|
| Backend `npm run build`, `npm test` | Build ok; 2946 Tests, 2925 bestanden, 20 übersprungen, 1 rot (Sperre der Anbieterpreise, siehe „Offen für den Owner“ Punkt 3, auch auf `main` rot) |
| `routeAcceptance`, `configure-research-app --check` | 10 von 10, ok |
| iOS-Unit-Tests | 1470 Tests, 4 übersprungen. Rot sind nur die drei StoreKit- und der eine Schlüsselbund-Test, die im Simulator bekannt rot sind. `ReleaseSurfaceTruthTests` suchte den Knopf noch in der alten Datei und ist angepasst |
| UI-Tests | Vergleich, Tagestouren, Anpassen, Bildkarte und `TrailMindCriticalPath`: am Ende alle grün. Drei Tests in Eingabe und Einstieg waren im langen Lauf einmal rot und in der Wiederholung grün |
| Release-Build (Simulator) | ok |
| Gespeicherte 3-Tage-Tour mit echten Diensten | „ein Tag kürzer“ → 2 Tage, 31,2 km; „mach einen Tag kürzer“ → 3 Tage, 45,4 km, längster Tag 18,0 km; je 3 bis 6 Sekunden |

## Nicht geprüft

- Auf einem echten iPhone installiert (31.12.2026, signierter Debug-Build). Gesten auf der Karte, Haptik, VoiceOver mit Ton, WeatherKit und Sign in with Apple sind dort noch nicht abgenommen.
- Der Umbau „nach dem dritten Handytest“ lief nur im Simulator. Das Wischen der Fläche und das Ziehen von Punkten fehlen noch auf einem echten iPhone; dort ist der Stand davor. Das kleine iPhone (SE 3) und der Release-Prüfer liefen zuletzt am 30.12.
- Gemeinsame Ausflüge nur gegen Testdaten und eine lokale Datenbank, nie zwischen zwei Geräten.
- Anpassen mit echtem Routing-Dienst und echter KI wurde lokal ausprobiert, nicht über den öffentlichen Server.

## Offen für den Owner

1. Gemeinsame Ausflüge einschalten: braucht die Anmeldung mit Apple in Produktion, `api.getwanderful.app` und eine Änderung an der Datenbank. Die Schritte stehen in [shared-outings.md](../../backend/docs/shared-outings.md).
2. Die Datenschutzseite nennt GraphHopper als Wegdienst. Wandern läuft auf diesem Stand über openrouteservice, sobald es eingeschaltet wird. Der Text dazu gehört zur Entscheidung über den Anbieter und ist hier nicht geändert.
3. Preise der Anbieter für 2027 prüfen und die Sperre in `backend/scripts/owner-phone-provider-budget.js` erneuern. Bis dahin ist ein Backend-Test rot.

Entschieden am 31.12.2026: Der Start wartet auf diesen Stand. Er bringt die Wanderplanung bis Phase 47 mit. App-Symbol, Website und Filme bekommen den neuen Buddy:

| Wo | Stand |
|---|---|
| App-Symbol | in diesem Branch, hell, dunkel und getönt ([app-icon](../design/app-icon/README.md)) |
| Website | live seit 31.12.2026 (PR #152 zusammengeführt) |
| Launch-Film | `codex/launch-video`, PR #136 |

Der Launch-Film zeigt nachgezeichnete App-Bildschirme aus der Zeit vor diesem Umbau. Vor der Veröffentlichung an die neuen Bildschirme anpassen.

## Nächster Schritt

Auf dem iPhone abnehmen. Danach die Vorgänger-Branches und diesen Stand gemeinsam nach `main` bringen; eine Zusammenführung geht sofort live.

## Weiterarbeiten

Branch holen, letzten Commit ansehen, diese Datei und `AGENTS.md` lesen. Bildschirme einzeln öffnen: Debug-Build mit `--trailmind-ui-testing --trailmind-ui-scenario core --trailbuddy-review-screen <name>`, die Namen stehen in `TrailMind/Testing/TrailBuddyReviewView.swift`.
