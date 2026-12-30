# Wanderful 1.0 auf dem iPhone prüfen

Für den letzten Durchlauf den für die Einreichung ausgewählten TestFlight-Build
und den freigegebenen öffentlichen Dienst verwenden. Ergebnisse privat ablegen.
Keine Apple-IDs, privaten Wege, Zahlungsdaten, Schlüssel oder Transaktionsnummern
in das Protokoll eintragen. Ein leeres Feld bedeutet „noch nicht geprüft“.

| Angabe | Wert |
| --- | --- |
| Datum, Build und Backend-Revision | |
| iPhone, iOS und App-Sprache | |
| Storefront und Testfall für das Probeabo | |
| Offene Fehler und Entscheidung | |

## Vor der ersten Route

- [ ] Die App öffnet sich ohne Entwickler-Menü. Englisch und Deutsch sind auswählbar.
- [ ] Die erste Frage nach der Sprachwahl öffnen und die App neu starten. Sprache und Frage bleiben erhalten. Den Zurück-Pfeil einmal antippen und prüfen, ob die Begrüßung erscheint.
- [ ] Einrichtung überspringen, ohne Konto fortfahren und eine Route per Text anfragen.
- [ ] Online-Planung zunächst ablehnen. Prüfen, dass noch keine Anfrage beim Planungsdienst ankommt. Danach bewusst zustimmen und den Ablauf wiederholen.
- [ ] Auf einem kleinen iPhone die Streckenwanderung öffnen. Start und Ziel müssen bei offener Tastatur erreichbar sein. Mit der Eingabetaste zum Ziel wechseln und die Eingabe abschließen. Erst die bewusste Bestätigung darf eine Anfrage auslösen.
- [ ] Standort verweigern und den Startort tippen. Anschließend „in meiner Nähe“ an einem öffentlichen Ort mit ungefährer und mit präziser Freigabe prüfen.
- [ ] Mikrofon und Spracherkennung erst ablehnen, dann erlauben. Die Aufnahme unterbrechen, den Text bearbeiten und vor dem Senden abbrechen. Die Texteingabe bleibt nutzbar.

## Route, Wetter und Orientierung

- [ ] Die erste eigene Route öffnen, speichern und nach einem Neustart ohne Kauf erneut öffnen. Die GPX-Datei in einem unabhängigen Programm prüfen.
- [ ] Im Wanderprofil 10 bis 15 km als übliche Tour wählen. Eine mehrtägige Strecke mit Start und Ziel ohne Gesamtlänge planen. Die Tagesvorgabe darf die gesamte Strecke nicht auf 12,5 km begrenzen. Danach eine Gesamtlänge ausdrücklich vorgeben und prüfen, ob sie berücksichtigt wird. Keine bestimmte Route als Ergebnis voraussetzen.
- [ ] Im Wetterblatt die Startzeit ändern. Die alte Vorhersage darf nicht als aktuell erscheinen. Die Quellenangaben von Apple im hellen und dunklen Modus auf Kachel, Wetterblatt und Packliste öffnen.
- [ ] Flugmodus und einen Start außerhalb des Vorhersagezeitraums testen. Fehlende Daten bleiben erkennbar. Nach Wiederverbindung erneut laden.
- [ ] An einem vertrauten öffentlichen Startpunkt die Routenführung starten, Bildschirm sperren und zu einer anderen App wechseln. Rückkehr, Fortschritt, Verbindungsverlust und Akkuverbrauch beobachten. Bei Pause und Ende müssen die Standortaktualisierungen aufhören.
- [ ] Nach erzwungenem Beenden die Führung manuell fortsetzen. Keine Garantie für Offline-Karten, offene Wege oder Sicherheit aus dem Ergebnis ableiten.
- [ ] Online-Planung im Profil abschalten. Gespeicherte Routen bleiben lesbar. Keine weitere Planungsanfrage oder Wiederholung ohne neue Zustimmung.

## Abos und Apple-Konto

- [ ] Eine zweite eigene Route öffnen. Jahres- und Wochenpreis, Laufzeit, automatische Verlängerung und rechtliche Links in beiden App-Sprachen prüfen. Maßgeblich ist der Preis auf Apples Kaufblatt.
- [ ] Mit berechtigtem und nicht berechtigtem Testkonto vergleichen. Nur das berechtigte Jahresabo darf sieben kostenlose Tage anzeigen. Das Wochenabo hat keine Probezeit.
- [ ] In der TestFlight-Sandbox abbrechen, kaufen, wiederherstellen und verwalten. Ablauf und Widerruf prüfen. Bei fehlendem Preis darf „Erneut versuchen“ keinen Kauf starten. Die erste Route bleibt zugänglich.
- [ ] Mit einem eigens dafür vorgesehenen Testkonto über Apple anmelden, abmelden und erneut anmelden. Eine abgebrochene Löschung lässt das Konto bestehen.
- [ ] Nur dieses Testkonto unter Profil → Konto löschen und mit Apple bestätigen. Widerruf der Apple-Freigabe und Löschung der Serversitzungen kontrollieren. Lokale Routen bleiben erhalten. Ein Abo wird getrennt bei Apple verwaltet.
- [ ] In einem getrennten Durchlauf die Anmeldung für Wanderful in den Apple-Einstellungen eines Testkontos widerrufen. Profil → Konto erneut öffnen. Die App muss zur erneuten Anmeldung auffordern. Den Zustand der Serversitzungen getrennt prüfen.

## Abschluss

- [ ] Die 25 Beispiele aus `route-checks.csv` einzeln in der jeweiligen Sprache prüfen, sobald die Live-Kosten freigegeben sind. Das Blatt enthält keine vorweggenommenen Ergebnisse. Besonders die beiden Beispiele für Apple Review (10 und 11) wiederholen.
- [ ] Beide Sprachen, große Schrift, VoiceOver und Farbschemata prüfen. Veraltete oder widersprüchliche Angaben im Store-Text berichtigen.
- [ ] Für `screenshot-plan.csv` nur echte Ergebnisse aus der freigegebenen Version aufnehmen. Private Orte, Testkonten und Kaufdialoge ausschließen. Die Größen in App Store Connect erneut abgleichen.
- [ ] Die Datenschutzangaben mit dem Bericht des signierten Archivs und den tatsächlich beobachteten Datenflüssen vergleichen. Im Profil die Datenschutz- und Supportlinks öffnen. Bei deutscher App-Sprache muss die Supportseite direkt „Hilfe auf Deutsch“ zeigen, nach dem Wechsel auf Englisch die englische Hilfe.
- [ ] Erst nach Klärung offener Fehler die Version und beide ersten Abos gemeinsam zur Prüfung vorbereiten.
