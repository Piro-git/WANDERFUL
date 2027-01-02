# App-Store-Start: Board

- Zielzweig: `codex/app-store-launch`, aufgebaut auf `codex/planning-ux-build` (12052f0) plus `codex/app-store-v1-readiness`
- Leitung: Thread „App-Store-Einreichung vorbereiten“. Arbeitsweise: [agent-swarm](../../.agents/skills/agent-swarm/SKILL.md)
- Ziel: Nach der Abnahme der neuen Oberfläche fehlen nur noch Käufe, Freigaben und der Gerätetest.
- Nichts davon ist in `main` oder live.

## Live geprüft am 2. Januar 2027

| Bereich | Stand |
|---|---|
| App Store Connect | Version 1.0 `PREPARE_FOR_SUBMISSION`, kein Build. Nur `en-US` angelegt, ohne Untertitel und Datenschutz-URL. Kategorie und Altersfreigabe leer |
| Abos | beide `READY_TO_SUBMIT` |
| Backend | `backend-zeta-amber-69.vercel.app/healthz` 200. `api.getwanderful.app/healthz` 404, die Domain ist dem Projekt nicht zugeordnet |
| Datenbank | Migrationen 001 bis 007, 009 und 010. 011 fehlt. Tabellen für Apple-Konten vorhanden |
| Signierung | Auf dem Mac liegt nur ein Entwicklungszertifikat, keines für den Vertrieb |
| Preise | Euro-Jahrespreis seit 31.12. 49,99 €. Code und Unterlagen nennen noch 44,99 € |

Der Buddy-Chat (`codex/buddy-chat`, a658b26, Entwurfs-PR #154) ist seit dem 2. Januar enthalten.

## Gesperrt für diesen Swarm

Der Thread „Wanderful Wanderrouten“ arbeitet an Oberfläche, Routen und Buddy-Chat
(`codex/buddy-chat`, `codex/planning-ux-build`). Ihm gehören `TrailMind/**`,
`TrailMindTests/**`, `TrailMindUITests/**`, `backend/src/**` samt Tests dazu, die
Arbeitskopien `planning-ux-build` und `hiking-phase40`, das iPhone und Xcode.
Ausnahme: A4 ändert nur die Preiszahlen in den unten genannten Dateien.

## Aufträge

| Nr. | Auftrag | Branch | Eigene Dateien | Status |
|---|---|---|---|---|
| A1 | Öffentliches Backend: Ablauf der Umschaltung, fehlende Einstellungen, Migration 011 | `codex/launch-backend` | `docs/release/PUBLIC_LANE_CUTOVER_PLAN_V1.md`, `backend/scripts/check-public-lane-config.js` mit Test, `backend/config.example.env` | zusammengeführt (e892b517), am echten Server noch kein Schritt ausgeführt |
| A2 | Wanderplanung in Produktion: Kartendaten, Wegdienst, Kontingente, Kosten | `codex/launch-hiking-hosting` | `docs/release/HIKING_PRODUCTION_V1.md` | zusammengeführt (f10387e). Die Wanderplanung braucht gehostete Kartendaten, sonst kein Start |
| A3 | Datenschutz, Einwilligung, Nennung der Quellen | `codex/launch-privacy` | Datenschutz- und Hilfeseiten der Website, `APP_STORE_SUBMISSION_V1.md` Abschnitt 3 | zusammengeführt (ac0a65d) |
| A4 | Store-Eintrag: Texte, Altersfreigabe, Prüfhinweise, Preis 49,99 € | `codex/launch-store-pack` | übriges `APP_STORE_SUBMISSION_V1.md`, `APP_STORE_START_DE.md`, `LAUNCH_V1_SCOPE_2026-11.md` (Preise), `TESTFLIGHT_ACCEPTANCE_V1.md`, `scripts/app-store-copy.py` mit Test, `superwall/tests/pricing.test.mjs`, Preiszahlen in `UITestLaunchSupport.swift`, `Wanderful.storekit`, `StoreKitCatalogTests.swift`, `TrailMindCriticalPathUITests.swift` | zusammengeführt (e982221), Swift-Preise noch ohne Xcode-Test |
| A5 | Archiv, Signierung, Upload zu TestFlight | `codex/launch-archive` | `docs/release/ARCHIVE_VERIFICATION.md`, neues Skript unter `scripts/` | zusammengeführt (c4a729e), echtes Archiv noch nie gebaut |
| A6 | Unabhängige Prüfung mit dem Blick von App Review (nur lesen) | keiner | keine | fertig, Funde unten |
| A7 | Buddy-Chat in Version 1.0: Store-Text, Altersangaben, Datenschutz, Prüfhinweise, Einwilligung als Text | `codex/launch-chat-pack` | `APP_STORE_SUBMISSION_V1.md`, `docs/release/app-store-v1/asc-fields.json`, `APP_STORE_START_DE.md`, `TESTFLIGHT_ACCEPTANCE_V1.md`, `DATA_FLOW_RETENTION_AND_DELETION.md`, Datenschutz- und Hilfeseiten der Website, `scripts/app-store-copy.py` mit Test, `docs/handoff/launch-privacy.md` | zusammengeführt (7001cf4). Website-Sätze bleiben verborgen, bis der Chat live ist |

Danach: Screenshots vom abgenommenen Stand, vollständige Tests auf dem
zusammengeführten Stand, Gegenprüfung durch ein anderes Modell.

## Entscheidungen des Owners vom 2. Januar 2027

1. Trailrun, Rad, Kinderwagen und Rollstuhl wechseln zu openrouteservice. Was nicht rechtzeitig fertig wird, ist zum Start ausgeblendet.
2. Tageslimit 45 Planungen (540 Einheiten) für TestFlight und die Prüfung durch Apple.
3. Der Buddy-Chat kommt in Version 1.0.
4. Kartenspeicher: noch offen, der Owner hat nach dem Ablauf gefragt.

## Funde

Von der Leitung im Code nachgeprüft, Stand fbc00ab. F1 bis F4 gehören dem Thread
„Wanderful Wanderrouten“ und gehen gesammelt dorthin, sobald A1 bis A3 fertig sind.

| Nr. | Quelle | Fund | Gewicht |
|---|---|---|---|
| F1 | A6 | `/api/edit-route` gibt es in `main` nicht. Ohne das neue Backend scheitert „Anpassen“ immer. Backend muss vor der App live sein | blockiert |
| F2 | A6 | Anpassen prüft amtliche Sperrungen nicht, die Planung schon (`planner.js:1616`, kein Gegenstück in `routeEditing/`). Eine geänderte Route kann durch eine gemeldete Sperrung führen | vor dem Start |
| F3 | A6, Leitung | Tageslimit: 30 Planungen gelten für alle zusammen, Anpassungen zählen mit. Die App sagt nur „kurz ausgelastet“. `server.js:498` verwirft `Retry-After` über 9999 Sekunden, die App liest es gar nicht. Trifft es einen Prüfer von Apple, ist die App für ihn unbenutzbar | vor dem Start |
| F4 | A6 | Allgemeine Fehlertexte ohne Route erscheinen auf Deutsch englisch (`orchestrationErrors.js:60`, `DynamicResearchPlanningClient.swift:330`) | klein |
| F5 | A6 | Zugang zur zweiten Route hängt an der Superwall-Einstellung „Gated“. Sie ist so gewollt, muss aber in TestFlight geprüft werden, auch ohne Netz mit aktivem Abo | Gerätetest |
| F6 | A4 | Ohne gemeinsame Ausflüge trägt „Einladen“ nur Namen ein (`OutingView.swift`). Vorschlag: „Personen“, solange das Teilen aus ist | vor dem Start |
| F7 | A4 | „Resume“ in der Routenführung sowie „Undo“ und „Redo“ für VoiceOver haben keine deutsche Übersetzung (`RouteGuidanceView.swift:495`) | klein |
| F8 | A4 | „Mehrere Tage“ steht auch bei Rad und Trailrun zur Wahl, Tagesetappen gibt es nur beim Wandern (`PlanEditors.swift`) | klein |
| F9 | Leitung | Kommt der Buddy-Chat in Version 1.0, ändern sich Store-Text, Altersangaben (`messagingAndChat`), Prüfhinweise, Einwilligung und Datenschutz | beim Entscheid |
| F10 | A3 | Die Einwilligung sagt nicht deutlich, dass Gemini den genauen Start bekommt („Von hier“ = Standort, `planner.js:178`), und nennt OpenStreetMap und Wikidata nicht. Fertige Texte und Version 5 in [launch-privacy](launch-privacy.md) | erledigt (a658b26) |
| F11 | A3 | `store: false` fehlt in drei Gemini-Aufrufen: `parseIntent.js:351`, `preparationEndpoint.js:61`, `selectedIntentPlanningAdapter.js:157`. Die übrigen setzen es | erledigt auf `codex/app-store-launch` |
| F12 | A3 | Routen von GraphHopper nennen OpenStreetMap weder in der GPX-Datei (`GPXExporter.swift:234`) noch auf der Routenseite (`RouteDetailView.swift:794`) | vor dem Start |
| F13 | A5, Leitung | SuperwallKit 4.16.1 verweist auf Kamera und Fotos, im Handy-Build nachgesehen. Ohne `NSCameraUsageDescription` und `NSPhotoLibraryUsageDescription` lehnt Apple den Upload wahrscheinlich ab (ITMS-90683). `TrailMind-Info.plist`, `InfoPlist.xcstrings` und `release-contract.json` müssen gemeinsam geändert werden | vor dem ersten Upload |
| F14 | A5 | Jede neue Build-Nummer muss vorher in `APP_ATTEST_ALLOWED_BUNDLE_VERSIONS` stehen, sonst weist der Server die App ab (`appAttestVerifier.js:285`) | Ablauf |
| F15 | A1, Leitung | Alle Nutzer teilen sich eine Adressgrenze: `backend/api/index.js` (Objekt für `createIntentRequestHandler`) gibt keinen `edgeIdentityResolver` mit, `server.js:200` nimmt dann die Adresse der Verbindung. Fertige Änderung im Umschaltplan, Abschnitt „Code finding“. Dass Vercel für alle dieselbe Adresse zeigt, ist nicht live gemessen | erledigt auf `codex/app-store-launch` |
| F16 | A1, Leitung | `backend/config/public-lane.example.env:54` nennt zwei Datenbankrollen, die es live nicht gibt. Richtig sind `pruner_role` und `migration_role` | erledigt auf `codex/app-store-launch` |
| F17 | A1 | Nach der Umschaltung endet die persönliche Testspur, direkt aus Xcode installierte Apps werden abgewiesen. Deshalb erst am Tag des ersten TestFlight-Uploads umschalten | Ablauf |
| F18 | A2, Leitung | Die Kartendaten für Gabelungen, Wald, Wegenetz und Ortsnamen liegen nur auf einem Mac und gelten 7 Tage. Online fehlen Speicher (Cloudflare R2), Adressen und der tägliche Lauf | blockiert |
| F19 | A2, Leitung | `hiking-map-refresh.yml` und die Archivschritte in `osm-places-refresh.yml` fehlten seit 88831f8. Auf `codex/app-store-launch` wiederhergestellt, beide bleiben aus, bis die GitHub-Variablen gesetzt sind | erledigt hier |
| F20 | A2, Leitung | Trailrun, Rad, Kinderwagen und Rollstuhl laufen immer über GraphHopper (`hikingProviders.js:23-26`). Der Gratis-Tarif erlaubt keinen kommerziellen Betrieb, der kleinste bezahlte kostet laut A2 69 € im Monat | entschieden, beim Wanderrouten-Thread. Trailrun klein, Rad mittel, Rollstuhl und Kinderwagen groß, zum Start eher ausblenden |
| F21 | A2, Leitung | `/readyz` prüft weder den openrouteservice-Schlüssel noch die Kartenadressen (`productionConfiguration.js:92`) | erledigt auf `codex/app-store-launch` |
| F22 | A2 | Fehlen genaue Kartendaten für ein Gebiet, sagt die App das nicht | vor dem Start |
| F23 | A2 | „Versuch es in einer Minute noch mal“ erscheint auch, wenn das Tageskontingent aufgebraucht ist (`RouteEditorWords.swift:126`) | klein, gehört zu F3 |
| F24 | Leitung | Nicht den GPS-Punkt an openrouteservice senden, sondern den nächsten Punkt auf einem öffentlichen Weg, siehe [Prüfung der Bedingungen](../release/OPENROUTESERVICE_TERMS_REVIEW.md) | vor dem Start |
| F25 | Leitung | Jede Nachricht im Buddy-Chat kostet 3 Einheiten aus dem gemeinsamen Tageslimit (`planTalk/contract.js:8`). Zehn Nachrichten plus Planung sind 42 von 540, also etwa 12 solche Touren am Tag für alle | überholt durch F31: eigenes Limit |
| F26 | A7, Leitung | Die Einwilligung gilt nur für „spätere Routen“, nicht für das Gespräch (`OnlinePlanningConsent.swift:76` auf `codex/buddy-chat`). Fertige Texte in [launch-privacy](launch-privacy.md), Abschnitt 1, 5 und 6 | erledigt (a658b26) |
| F27 | A7, Leitung | Buddys Antworten lassen sich nicht melden (Menü `BuddyTalkView.swift:82`), und der Aufruf setzt keine eigenen Sicherheitsfilter für Gemini (`talker.js:57`). Ob Apple beides verlangt, ist unklar | wartet auf den Owner |
| F28 | A7, Leitung | Buddys Anweisungen (`talker.js:35`, `:41`): „how fit everybody is“ lädt zu Gesundheitsangaben über andere ein, nichts zu medizinischem Rat, Selbstgefährdung und Flirten, und auf „Bist du ein Mensch?“ soll er ehrlich antworten dürfen | erledigt (a658b26) |
| F29 | A7, Leitung | Der KI-Hinweis im Chat steht nur vor der ersten Nachricht (`BuddyTalkView.swift:184`). Er soll sichtbar bleiben | erledigt (a658b26) |
| F30 | A7 | Lehnt Gemini eine Nachricht ab, bleibt sie im Verlauf und wird wieder gesendet. Das Gespräch kann festhängen (`BuddyTalkModel.swift:240`) | erledigt (a658b26) |
| F31 | A7 | Der Chat braucht ein eigenes Tageslimit und einen eigenen Ausschalter auf dem Server, damit er die Planung nicht aufbraucht | erledigt (a658b26), mit Postgres geprüft |
| F32 | A7 | Datenschutzseite in der App ohne Chat (`TrailMindAboutContent.swift:116`, `:221`), Mikrofon-Begründung nennt nur Routenwünsche (`TrailMind-Info.plist:101`) | erledigt (a658b26) |
| F33 | A7, Leitung | Die Prüfung der Datenschutzseiten las auch verborgene Sätze. Sie liest jetzt die gebauten Seiten in `site/` | erledigt hier |
| F34 | Wanderrouten | Eine gemessene Planung kostete mit dem Gemini-Preis von 2027 knapp 13 US-Cent, im Dezember waren es hochgerechnet etwa 9. Ein Messwert. Vor dem öffentlichen Start mit mehreren Anfragen neu messen | vor dem öffentlichen Start |

Der neue Archiv-Test läuft bewusst nur lokal, weil GitHub-Minuten auf macOS zehnfach zählen.
