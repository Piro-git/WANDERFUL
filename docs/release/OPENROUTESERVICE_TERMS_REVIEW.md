# openrouteservice: Dürfen wir das so nutzen?

Recherche vom 2. Januar 2027, keine Rechtsberatung. Gelesen wurden die
[Nutzungsbedingungen](https://account.heigit.org/info/tos) und
[Tarife](https://account.heigit.org/info/plans) von HeiGIT (Heidelberg), die Lizenz
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/legalcode.en) und das
Urteil [EuGH C-413/23 P](https://www.uni-bamberg.de/fileadmin/datenschutz/Gerichtsentscheidungen/EuGH-Urteil_vom_04.09.2025_-_Rechtssache_C-413-23_P.pdf).

## Ergebnis

| Frage | Antwort | Sicherheit |
|---|---|---|
| Bezahlte App mit dem Gratis-Tarif? | Ja. HeiGIT-Team am 12.10.2026: „commercial usage is allowed under the Standard Plan“ ([Forum](https://ask.openrouteservice.org/t/8079)) | klar |
| Muss die App oder ihr Code offen sein? | Nein. Die Lizenz gilt für die Ergebnisse, also Routenlinie und Werte. Werden sie mit anderem gesammelt, bleibt das andere frei ([CC-FAQ](https://creativecommons.org/faq/)) | gut belegt |
| Dürfen wir Routen hinter dem Abo zeigen? | Die Lizenz erlaubt kommerzielle Nutzung. Wir dürfen Nutzern aber nicht verbieten, die Routenlinie weiterzugeben | gut belegt |
| Ist ein GPS-Start „personal data“? | Offen. HeiGIT: „cannot be determined by HeiGIT“. Ihre Bedingungen verbieten, „personal data“ zu senden | **Restrisiko** |

## Der GPS-Start

- **Für uns** ist er ein personenbezogenes Datum, denn unser Server kennt das Gerät. Die Datenschutzerklärung muss HeiGIT als Empfänger nennen, auch wenn HeiGIT niemanden erkennt (EuGH, Rn. 111 und 112).
- **Für HeiGIT** spricht viel dagegen. Unser Server sendet nur Punkte, Sprache und Routenvorgaben, keine Kennung und keine Adresse des Nutzers (`hikingProviders.js`, `orsRequest`). Pseudonyme Daten sind laut EuGH nicht für jeden Empfänger personenbezogen (Rn. 82 bis 86). Ein Start direkt an einer Wohnadresse bleibt der schwache Punkt. Das Urteil betrifft eine gleichlautende EU-Verordnung, nicht wörtlich die DSGVO.
- **Praktische Folge eines Verstoßes:** HeiGIT könnte das Konto sperren, dann fällt die Wanderplanung aus.

**Empfehlung:** Nicht den GPS-Punkt senden, sondern den nächsten Punkt auf einem öffentlichen Weg aus unseren eigenen Kartendaten. Den kurzen Weg dorthin zeigt die App als solchen. Ohne Kartendaten für das Gebiet wird der Start gerundet. Das senkt das Risiko deutlich, beseitigt es aber nicht ganz.

## Was die App erfüllen muss

1. „© openrouteservice by HeiGIT | Data from OpenStreetMap“ und der Lizenzhinweis an jeder Route, auch in GPX-Dateien. Ist für Wandern schon eingebaut.
2. Keine Regel, die das Weitergeben einer Route verbietet, und kein Kopierschutz auf der GPX-Datei.
3. HeiGIT in Datenschutzseiten, Einwilligung und Prüfhinweisen.
4. Ein einziges Konto. Mehrere Konten, um mehr Abfragen zu bekommen, sind verboten.
5. Die App sagt weiter, dass Routen eine Planungshilfe sind. HeiGIT rät von openrouteservice als einziger Quelle ab, wo viel von den Daten abhängt, und nennt dabei auch Wintersport.

## Grenze für das Wachstum

2.000 Abfragen am Tag und 40 in der Minute. Einen größeren Tarif für Firmen gibt es nicht, und eine zugesagte Verfügbarkeit auch nicht. Danach bleibt nur, openrouteservice selbst zu betreiben oder einen anderen Anbieter zu bezahlen. Für TestFlight und die ersten Nutzer reicht es.

## Fragen für einen Anwalt

Nicht nötig, um weiterzubauen, aber vor dem öffentlichen Start sinnvoll:

1. Ist ein auf einen öffentlichen Weg verschobener Startpunkt ohne Kennung ein „personal data“ im Sinn der Bedingungen von HeiGIT?
2. Genügt HeiGIT als genannter Empfänger, oder braucht es einen Vertrag zur Auftragsverarbeitung? Die Bedingungen bieten keinen an.
3. Gilt die Weitergabepflicht der Lizenz auch für Routen, die Wanderful aus mehreren Antworten zusammensetzt? Vorsorglich behandeln wir sie so.
