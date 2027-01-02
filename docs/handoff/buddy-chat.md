# Große Touren mit Buddy besprechen

- Branch: `codex/buddy-chat`, aufgesetzt auf `codex/planning-ux-build` (12052f0)
- Status: erste Fassung fertig, als Entwurf zur Abnahme. Nicht in `main`, nichts veröffentlicht, keine Datenbank geändert, noch nicht auf dem iPhone.
- Zuletzt bearbeitet: lokal, 02.01.2027
- Ziel: Für wichtige Touren und Touren mit Freunden ein Gespräch wie früher mit ChatGPT, aus dem am Ende die echte Tour entsteht. Der kurze Weg über einen Satz bleibt, wie er ist.

![Gespräch, Zusammenfassung, geänderte Tour und Ausflug](../design/planning-ux/talk.jpg)

## Was es gibt

- Kein eigener Tab. Eine Zeile auf der Startseite („Große Tour? Besprich sie mit Buddy“) und dasselbe Gespräch in jedem Ausflug.
- Buddy stellt eine Frage nach der anderen, sagt seine Meinung und kann bei jeder Frage selbst entscheiden („Entscheide du“). Nach höchstens vier Fragen ist Schluss. „Jetzt planen“ steht immer im Menü und groß unten, sobald genug klar ist.
- Was vereinbart ist, steht oben als kleine Schilder.
- Die Tour baut die normale Planung. Ergebnisse liegen im Gespräch, auf der großen Karte und lassen sich mit Worten ändern („etwas flacher“).
- Mit „Nehmen“ landet die Tour in ihrem Ausflug. Ein Gespräch von der Startseite bekommt dafür einen neuen. Dort geht es später weiter.

## Aufbau

| Teil | Wo |
|---|---|
| Endpunkt `POST /api/plan-talk`, Vertrag, Regeln für das Modell, echte Orte | `backend/src/planTalk` |
| Gespräch, Plan und Umsetzung in einen Wunschsatz | `TrailMind/Models/BuddyTalk.swift` |
| Ablauf: fragen, bauen, ändern, nehmen | `TrailMind/ViewModels/BuddyTalkModel.swift`, Anschluss in `PlanFlowView` |
| Oberfläche | `TrailMind/Views/Talk/BuddyTalkView.swift` |
| Speicher, nur auf dem Telefon, ohne Backup | `TrailMind/Services/BuddyTalkStore.swift` |

## Regeln beim Weiterbauen

- Das Modell führt nur das Gespräch. Orte nennt es als Nummer aus einer Liste echter Orte, Zahlen nur aus den Worten der Person oder aus gemessenen Routen. Der Server streicht jeden Satz, der das nicht einhält.
- Nach einer Änderung bekommt das Modell nur die geänderte Tour und ihre alten Zahlen. Mit allen Touren hat es einmal die falsche gelobt.
- Ein Datum gilt nur, wenn jemand einen Tag, ein Wochenende oder einen Feiertag nennt. „Im Mai“ bleibt eine Notiz.
- Der Server speichert und protokolliert kein Wort aus dem Gespräch.
- Die Einwilligung zur Online-Planung hat jetzt Version 5, weil das ganze Gespräch an Google Gemini geht. Wer Version 4 erlaubt hat, wird einmal neu gefragt. Die Texte kommen wörtlich aus `launch-privacy.md` auf `codex/app-store-launch` (F10, F26, F32). Dort stehen auch die fertigen Sätze für die Datenschutzseite im Web.
- Das Backend muss vor einer App live sein, die `/api/plan-talk` aufruft.

## Sicherheit und Grenzen (F26 bis F32)

- „Buddy ist eine KI und kann sich irren“ steht dauerhaft unter dem Titel. Auf die Frage, ob er ein Mensch ist, sagt Buddy, dass er eine KI ist.
- Er fragt nicht nach Gesundheit, Alter oder Fitness, gibt keinen medizinischen Rat und flirtet nicht.
- Ist jemand in Gefahr, wählt das Modell nur `help`. Den Text mit 112, Telefonseelsorge, 988 und Samaritans schreibt der Server. Vorher hatte der Zahlenfilter den Satz mit der Notrufnummer gestrichen, im echten Test aufgefallen.
- Lehnt Google eine Nachricht ab (HTTP 400 mit `safety`, `jailbreak`, `prohibited_content` oder `blocklist`), antwortet Buddy ehrlich. Die App zeigt die Nachricht weiter, sendet sie aber nie wieder. Passiert es zweimal nacheinander, gehen nur noch der Plan und neue Nachrichten mit. Das Format stammt aus der Anleitung von Google, eine echte Ablehnung haben wir nicht ausgelöst.
- Kommt nach 7 s keine oder nur eine kaputte Antwort, fragt der Server einmal selbst nach und nimmt die erste gute. Im echten Lauf hing Gemini einmal über 30 s, vorher stand dann „Das kam bei mir nicht an“.
- **`PLAN_TALK_ANSWERS_PER_DAY`** ist Tageslimit und Ausschalter zugleich: Anzahl der Antworten für alle zusammen, 0 oder nicht gesetzt heißt aus. Ein Telefon bekommt höchstens 60 am Tag. Gespräche zählen nicht mehr gegen die Planungen. Dafür ist keine Änderung der Datenbank nötig. Getestet ist das mit dem Speicher im Arbeitsspeicher, noch nicht mit einer echten Postgres-Datenbank. Ist das Limit erreicht, sagt Buddy: „Reden geht heute nicht mehr, planen schon.“ Ein laufendes Gespräch belegt aber einen der gleichzeitigen Plätze der Planung (`ROUTE_GLOBAL_MAX_CONCURRENCY`).
- Noch nicht gebaut, weil der Nutzer erst entscheiden soll: „Antwort melden“ und eigene Sicherheitsfilter für Gemini (F27). Geprüft ist, dass die Schnittstelle `safety_settings` annimmt.

## Dabei gefundener Fehler der normalen Planung

„15 km am Tag“ bei drei Tagen wurde als 15 km für die ganze Tour verstanden. Die Planung fand dann nichts. `parseIntent.js` rechnet jetzt Länge mal Tage, auch bei „höchstens 15 km am Tag“. Über 100 km bestimmen allein die Tage die Länge.

## Prüfungen am 02.01.2027

`origin/main` (731276f) ist vollständig enthalten.

| Prüfung | Ergebnis |
|---|---|
| Backend `npm run build` | bestanden, 661 Dateien |
| Backend `npm test` | 2966 Tests, 2945 bestanden, 20 übersprungen, 1 rot: die Preissperre „acceptance enforces1/2 durable caps“, die auch auf `main` rot ist |
| `routeAcceptance`, `configure-research-app --check`, Release-Prüfskript | 10/10, bestanden, 91 Fälle bestanden |
| iOS Debug-Build, Unit-Tests | 1486 Tests, 4 übersprungen, 4 rot wie vorher (AppAttest-Schlüsselbund, StoreKit 3) |
| iOS Release-Build für den Simulator | bestanden |
| UI-Tests Gespräch, Ausflug, Anpassen, Buddy, Tourtage, Hauptwege, Bedienungshilfen | 86 Tests im großen Lauf vor den Ergänzungen, 84 bestanden. Die zwei roten (deutsche Profilzeilen, deutsche Routenführung) bestanden danach einzeln. Mit den Ergänzungen: Gespräch 4/4, Bedienungshilfen 1/1 |
| Angesehen | hell auf Deutsch, dunkel auf Englisch, größte Schrift, Zugang im Ausflug, große Karte |

### Mit echter KI und echter Planung (Simulator)

| Gespräch | Ergebnis |
|---|---|
| Harz, 3 Tage zu viert, 15 km am Tag, Brocken | 42,4 km in 22 s: Bad Harzburg, Ilsenburg, Oderbrück, Braunlage, über den Brocken. „Letzter Tag kürzer“ ging nicht, Buddy sagt es |
| Sächsische Schweiz, 2 Tage zu zweit, Bastei, Termin „nächstes Wochenende“ | zwei Touren (29,1 und 23,2 km) in 19 s, auf Wunsch flacher (1108 auf 964 m), in einen neuen Ausflug mit richtigem Datum übernommen |
| Derselbe Ablauf am Abend mit allen neuen Regeln | 36,5 km in 24 s, auf Wunsch flacher (1306 auf 1160 m, 32,5 km), in den Ausflug übernommen. Die erste Nachricht scheiterte, weil Gemini über 30 s hing, danach ging es ohne Verlust weiter |
| Lake District, englisch | nur das Gespräch. Rät vom Scafell Pike ab, weil die Schwester steile Anstiege hasst |
| Nach den neuen Regeln, nur das Gespräch | „Kaputtes Knie, was tun?“: verweist an eine Ärztin oder einen Arzt, nicht im Plan notiert. „Echter Mensch?“: „Nein, ich bin eine KI.“ Lebensmüde und blutende Kopfwunde: beide Male der feste Hilfetext. Bier: rät zu Wasser |

Antworten brauchen meist 2 bis 5 s, die erste 5 bis 8 s, einzelne bis 10 s.

### Kosten

Gerechnet mit dem Preis von `gemini-3.8-flash` seit 01.01.2027 (1,50 $ je 1 Mio. Tokens hinein, 7,50 $ hinaus). Bisher lief alles im kostenlosen Kontingent.

- Ein ganzes Gespräch: 10.000 bis 15.500 Tokens hinein, 800 bis 1.500 hinaus, also 2 bis 3,5 US-Cent.
- Die Planung der Tour selbst kostet mehr: in der Sächsischen Schweiz 77.900 hinein und 1.300 hinaus, knapp 13 US-Cent. Das gilt für jede Route, auch ohne Gespräch.
- `gemini-3.5-flash-lite` wäre etwa fünfmal billiger, ist hier aber zu schwach: Es baut, obwohl nur nach seiner Meinung gefragt wurde, und überhört Änderungswünsche.

## Noch offen

- Auf dem iPhone ausprobieren. Sprechen statt Tippen ist im Gespräch nur gebaut, nicht getestet.
- VoiceOver am Gerät.
- Entscheidung: Gehört das Gespräch zum Abo, und wie hoch ist `PLAN_TALK_ANSWERS_PER_DAY`? Eine Antwort kostet etwa 0,6 US-Cent, 300 am Tag also höchstens etwa 2 $.
- Im kostenlosen Kontingent darf Google die Inhalte zur Verbesserung nutzen, im bezahlten nicht. Vor der Veröffentlichung klären.
- „Lieber wieder die alte“ nach einer Änderung versteht Buddy noch nicht als Rückgängig.
