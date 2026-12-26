# Wanderful 1.0 für App Store Connect

**Arbeitsstand für die Einreichung.** Dieses Paket enthält Textentwürfe
und Prüflisten. Es enthält keine Zugangsdaten, echten Screenshots oder
signierten Builds. Die Version wurde damit weder hochgeladen noch eingereicht.

## Wo gehört was hin?

| Bereich in App Store Connect | Dateien im Export |
| --- | --- |
| App-Informationen | `en-US/` und `de-DE/` mit Name und Untertitel |
| Version 1.0 | Beschreibung, Werbetext, Keywords und Support-URL je Sprache. Die optionale Marketing-URL erst nach Freigabe der Landingpage verwenden. |
| App-Datenschutz | Datenschutz-URL je Sprache. In `privacy-checks.csv` stehen alle 35 Datentypen. Abschnitt 3 von `APP_STORE_SUBMISSION_V1.md` erklärt die Annahmen. |
| Abonnements | `subscriptions/annual/` und `subscriptions/weekly/` zum Abgleich mit den bestehenden Produkten. Die Produkt-IDs beibehalten. |
| App Review | `review/app.txt` für die App sowie `review/annual.txt` und `review/weekly.txt` für die Abos. Persönliche Kontaktdaten direkt im Portal eintragen. |
| TestFlight | `testflight/en-US/` und `testflight/de-DE/` für Beschreibung und Testhinweise |
| Geräteprüfung | `testflight/TESTFLIGHT_ACCEPTANCE_V1.md` und `testflight/route-checks.csv` für einen privaten Durchlauf auf einem echten iPhone |
| Bilder | `screenshot-plan.csv` enthält Vorschläge für Reihenfolge, Größen und Bildunterschriften. |

## Was vor der Einreichung noch passieren muss

1. **Dienste freigeben.** Kostenrahmen und Nutzungsrechte für Hosting, Karten,
   Routing und KI bestätigen. Den Schlüssel für die Apple-Anmeldung im
   geschützten Serverbetrieb hinterlegen. Niemals per Chat oder in Git teilen.
2. **Produktion prüfen.** Die öffentliche API, App Attest für TestFlight und
   App Store, Apple-Anmeldung und die Löschung des Testkontos prüfen.
   Die Hilfs- und Datenschutzseiten in beiden Sprachen veröffentlichen und
   mit den tatsächlich genutzten Diensten vergleichen.
3. **Build und Abos prüfen.** Den final konfigurierten Build mit dem
   richtigen Apple-Team signieren und validieren. Über TestFlight Anmeldung,
   Routen, Wetter, Spracheingabe, Hintergrundführung, Käufe und Wiederherstellung
   prüfen. Für die Abopreise gilt die Anzeige des jeweiligen App Store.
4. **Store-Eintrag abschließen.** Im bestehenden Eintrag für `app.getwanderful.ios`
   die Namen, Zielmärkte, Altersfreigabe, Rechte, Datenschutz, Exportangaben und
   EU-Händlerprüfung kontrollieren. Die Texte an den getesteten Funktionsumfang
   anpassen und die echten Screenshots einfügen.
5. **Gemeinsam zur Prüfung vorbereiten.** Den geprüften Build wählen und
   beide ersten Abos derselben Einreichung hinzufügen. Die Anmeldung ist
   optional. Für Gäste muss die erste eigene Route einschließlich Routenführung
   ohne Abo nutzbar bleiben. Freigabezeitpunkt und tatsächliche Einreichung
   separat bestätigen.

In `privacy-checks.csv` sind die Spalten `draft_*` Entwürfe. Die Spalte
`expected_manifest` zeigt, was die im Projekt erwarteten Datenschutzmanifeste
angeben. Auch Daten, die dort fehlen, können beim Server oder bei einem
Dienstleister anfallen. Die Spalten `final_*` erst nach dem Abgleich mit dem
Datenschutzbericht des signierten Archivs und den tatsächlich genutzten Diensten
ausfüllen. Unter `evidence` reichen kurze Verweise ohne persönliche Daten.

Die ausführliche Prüfreihenfolge steht in `APP_STORE_SUBMISSION_V1.md`,
Abschnitte 8 bis 10. Das ausgefüllte Testprotokoll bleibt privat.
