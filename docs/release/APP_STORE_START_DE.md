# Wanderful 1.0 für App Store Connect

**Arbeitsstand für die Einreichung.** Dieses Paket enthält Textentwürfe
und Prüflisten. Es enthält keine Zugangsdaten, echten Screenshots oder
signierten Builds. Die Version wurde damit weder hochgeladen noch eingereicht.

## Stand am 2. Januar 2027

- **Die nächste technische Hürde ist die öffentliche API.**
  `api.getwanderful.app/healthz` antwortet mit HTTP 404
  (`DEPLOYMENT_NOT_FOUND`), die Adresse ist keinem Deployment zugeordnet.
  Das Backend muss außerdem den Stand mit Routen ändern, Unterkünften am
  Tagesziel und dem Chat mit Buddy haben. Sonst stimmen Beschreibung und Prüfhinweise nicht.
- **Der Chat mit Buddy ist in Version 1.0.** Er steht jetzt in Beschreibung,
  Altersfreigabe, Datenschutzangaben und Prüfhinweisen. Die Texte stimmen erst, wenn
  der Chat im öffentlichen Backend läuft. Vorher auch die vorbereiteten Abschnitte auf
  den Datenschutz- und Hilfeseiten einschalten. Offen ist, ob die App einen Knopf
  „Antwort melden“ bekommt. Empfehlung: ja, vor der Einreichung. Alles dazu in
  `APP_STORE_SUBMISSION_V1.md`, Abschnitt 8, Punkt 17.
- **App Store Connect ist fast leer.** Am 2. Januar nur gelesen: App-Eintrag
  und Version 1.0 existieren, kein Build, nur Englisch mit Namen. Untertitel,
  Datenschutz-URL, Beschreibung, Kategorie, Altersfreigabe und Prüfhinweise
  fehlen. Die Freigabe steht auf „automatisch“. Beide Abos sind
  „Ready to Submit“, ihre Namen sind in beiden Sprachen eingetragen.
- **Preise.** Jahresabo 49,99 €, Wochenabo 6,99 € (Montenegro 39,99 € und
  5,99 €, USA 39,99 $ und 5,99 $). Beim Jahresabo in App Store Connect nie
  „equalize“ wählen, das würde die von Hand gesetzten Europreise
  überschreiben.
- **Vor der Freigabe sind Entscheidungen nötig.** Zielmärkte, Kostenlimits,
  kommerzielle Nutzung der Dienste und die endgültigen Datenschutzangaben
  bestätigen. Das verbundene Vercel-Team nutzt den Tarif Hobby. Für den
  kommerziellen Start das [Hosting](https://vercel.com/legal/terms) klären.
  Wanderungen berechnet openrouteservice von HeiGIT (Heidelberg), dort ist die
  kommerzielle Nutzung erlaubt. Trailrun, Rad, Kinderwagen und Rollstuhl ziehen nach
  oder sind zum Start ausgeblendet. Solange Wege noch über
  [GraphHopper](https://www.graphhopper.com/terms/) laufen, dort einen geeigneten
  Tarif oder die Freigabe zur kommerziellen Nutzung nachweisen. Für Nutzer im EWR,
  in der Schweiz und im Vereinigten Königreich setzt [Google Gemini](https://ai.google.dev/gemini-api/terms)
  kostenpflichtige Dienste voraus. Rechteinhaber und Kontakt für App Review
  ausschließlich in App Store Connect eintragen.
- **Wanderful ist für Erwachsene vorgesehen.** Wer online plant, bestätigt
  selbst, mindestens 18 zu sein. Die App fragt bei Apple keine Altersgruppe
  ab. Vor der Auswahl der Länder prüfen, ob die
  [regionalen Vorgaben zur Altersprüfung](https://developer.apple.com/support/age-assurance/)
  weitere Schritte erfordern. Die Einstufung im Store und die Abfrage in
  der App sind getrennte Schritte.

## In einem Durchgang ausfüllen

`asc-fields.json` enthält alles, was in App Store Connect einzutragen ist, in
den Namen, die Apple verwendet. Fünf Dinge trägst du selbst ein, sie stehen als
Platzhalter in doppelten geschweiften Klammern darin: Rechteinhaber, Vorname,
Nachname, E-Mail und Telefon. Diese Angaben nie in das Repository schreiben.

| Schritt | Wo | Was du tust | Was danach dasteht |
| --- | --- | --- | --- |
| 1 | App-Informationen | Deutsch als zweite Sprache hinzufügen. Untertitel und Datenschutz-URL für beide Sprachen eintragen. | Beide Sprachen haben Name und Untertitel. |
| 2 | App-Informationen | Kategorie Navigation, zweite Kategorie Reisen. | Beide Kategorien sind sichtbar. |
| 3 | Altersfreigabe | Zuerst Buddys Antworten prüfen (Abschnitt „Mit Buddy besprechen“ der Geräteliste). Dann den Fragebogen nach Abschnitt 4 beantworten und auf 18+ anheben. „Messaging and Chat“ bleibt „Nein“, weil Apple damit Nachrichten zwischen Nutzern meint. | Die App zeigt **18+**. |
| 4 | Version 1.0 | Beschreibung, Werbetext, Keywords und Support-URL je Sprache einfügen. Marketing-URL leer lassen. Rechteinhaber eintragen. | Kein Pflichtfeld ist rot. |
| 5 | Version 1.0, App Review | „Anmeldung erforderlich“ aus. Prüfhinweise aus `review/app.txt`, Kontakt eintragen. | Die Hinweise sind vollständig zu sehen. |
| 6 | Version 1.0, Freigabe | „Diese Version manuell freigeben“ wählen. | Nichts geht ohne deinen Klick live. |
| 7 | Abonnements | Prüfhinweise beider Abos mit `review/annual.txt` und `review/weekly.txt` vergleichen. Preise nicht ändern. | Beide bleiben „Ready to Submit“. |

Screenshots, App-Datenschutz, Länder, Build und das Absenden kommen danach.

## Wo gehört was hin?

| Bereich in App Store Connect | Dateien im Export |
| --- | --- |
| App-Informationen | `en-US/` und `de-DE/` mit Name und Untertitel |
| Version 1.0 | Beschreibung, Werbetext, Keywords und Support-URL je Sprache. Die optionale Marketing-URL erst nach Freigabe der Landingpage verwenden. |
| App-Datenschutz | Datenschutz-URL je Sprache. In `privacy-checks.csv` stehen alle 35 Datentypen. Abschnitt 3 von `APP_STORE_SUBMISSION_V1.md` erklärt die Annahmen. |
| Abonnements | `subscriptions/annual/` und `subscriptions/weekly/` zum Abgleich mit den bestehenden Produkten. Die Produkt-IDs beibehalten. |
| Alles auf einmal | `asc-fields.json` |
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
   richtigen Apple-Team signieren und validieren. Über TestFlight die Liste in
   `testflight/TESTFLIGHT_ACCEPTANCE_V1.md` durchgehen. Käufe in der [TestFlight-Sandbox](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox)
   werden nicht abgebucht. Maßgeblich ist der Preis auf Apples Kaufblatt.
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

Für die Bilder empfiehlt sich je Sprache das Hochformat **1206 × 2622**
und **1320 × 2868**. So sind das mittlere und das große Display aus
[Apples Größenübersicht](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
abgedeckt. Die 32 Zeilen im Plan ergeben sich aus acht Vorschlägen in zwei
Größen und zwei Sprachen. Vor dem Hochladen die aktuellen Pflichtfelder in
App Store Connect prüfen.

Die ausführliche Prüfreihenfolge steht in `APP_STORE_SUBMISSION_V1.md`,
Abschnitte 8 bis 10. Das ausgefüllte Testprotokoll bleibt privat.
