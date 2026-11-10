# Backend routing and tests

- Branch: `codex/backend-routing-and-tests`; Ausgangspunkt: frisch geprüftes `origin/main` `0b5614f2aafc0d6deac7247685093929bafbc54f`.
- Status: Backend bereit zum Review; Launch-Verifikation beim echten Provider bleibt offen, daher Draft-PR.
- Letzter Writer: lokaler Backend-Agent; Checkpoint abgeschlossen, keine parallelen Writer auf diesem Branch.
- Umfang: `backend/` und diese Handoff-Datei. Keine iOS-/Xcode-Änderung, kein iOS-Build, kein Deployment, keine Datenbankänderung.

## Die neun roten Tests auf main

Reproduziert mit Node 22.22.3 und `npm ci --ignore-scripts --no-audit --no-fund`, leerer Prozessumgebung außer PATH/HOME/TMPDIR. Baseline: 2.229 Tests, 2.202 bestanden, neun fehlgeschlagen, 18 absichtlich übersprungen. GitHub-Beleg: [fehlgeschlagener main-Run](https://github.com/Piro-git/WANDERFUL/actions/runs/42647274006).

Alle neun prüfen nachweislich überholte Erwartungen/Fixtures; keine Produktionsgrenze wurde zum Bestehen angehoben. Die Referenzen unten sind bestehende Commits, überprüft mit Git-Historie und aktuellem Source.

| Nr. | Test (Datei unter `backend/test/`) | Ursache und Korrektur |
| --- | --- | --- |
| 1 | `backtrackingFeedback.test.js`: meaningful two-attempt correction | Fixture injiziert 120.000 ms, aber `3fffd31` führte maximal 115.000 ms ein (`planningTime.js`). Aktuelles Limit verwenden; zwei echte Router-Versuche, Korrektur-Feedback und alle Metrik-Assertions bleiben erhalten. |
| 2 | dieselbe Datei: terminal failure / late revision | Dasselbe ungültige Limit verhinderte den getesteten Pfad. Zusätzlich muss die späte Antwort **vor** der reservierten Finalisierung eintreffen, um den Revisionsblocker statt eines allgemeinen Timeouts zu testen. Uhr jetzt 500 ms vor der Phasengrenze; weiterhin exakt ein Route-Aufruf, `research_no_acceptable_route`, `routes_exhausted` bzw. `deadline_insufficient`. |
| 3 | dieselbe Datei: untrusted metric fields | Folgefehler des ungültigen Limits: Modell-History und Diagnose entstanden nie. Fixture korrigiert; unverändert wird jedes manipulierte Evidenzfeld an beiden Grenzen verworfen. |
| 4 | `interactionMetrics.test.js`: successful planner metrics | Erwartet alten Parent-Rest von 150.000 ms statt 115.000 ms seit `3fffd31`. Exakter Snapshot nutzt jetzt das deklarierte aktuelle Limit; Byte-, Token-, Dauer- und Privacy-Prüfungen unverändert. |
| 5 | dieselbe Datei: timeout / parent bound 150000 | Injiziert ein inzwischen unzulässiges Parent-Limit. Prüft jetzt aktuelles Maximum und weiterhin 20.000 ms; unveränderte exakte Timeout-/Usage-/Charging-Prüfungen. |
| 6 | `loopCircuitRevision.test.js`: existing records disclosed once | `3fffd31` führte ausdrücklich Wiederverwendung eines exakt und innerhalb des Suchradius eindeutig bekannten Namens im aktuellen Request ein. Test erwartete trotzdem einen Resolver-Aufruf. Erwartet jetzt exakt null plus `reusedIdentity === true`; History-, Quellen- und Payload-Prüfungen bleiben. Keine Aussage global eindeutiger Ortsnamen. |
| 7 | `plannerFailureDiagnostics.test.js`: review reservation | `60f1ea8`/`54d659d` reservieren Finalisierung bereits **vor** dem nächsten Modellturn. Test erwartete erst den späteren Routing-Guard. Prüft jetzt exakt `planner_turn_budget`, `selection_route_reserve`, used=1/held=4/limit=5 sowie null Routen. |
| 8 | `routeCorrectionFeedback.test.js`: optional omission (false) | Seit `8416300` wird eine reine Löschkorrektur zu Start–einziger Überlebender–Start als unzureichend geformte Rundtour abgefangen. Test fügt einen registrierten Rückweg-Punkt hinzu und behält den Pflichtort. Weiterhin exakt zwei Provider-Routen; Entfernen des Pflichtorts blockiert weiterhin vor dem zweiten Aufruf. |
| 9 | `routeFailureDiagnostics.test.js`: reservation failure | Früherer Modellturn-Guard wie Nr. 7. Prüft jetzt exakte frühere Budgetdiagnose (used=1/held=1/limit=2), einen Modellturn, null Routen und keinerlei erfundene Messwerte/Routenablehnung. |

Zusätzlicher Fehler im nachgelagerten CI-Schritt `quality-gates/routeAcceptance.test.js`: `76604a4` behält bereits vermessene, akzeptierte Routen bei unbrauchbarer Reviewer-Prosa und erzeugt die öffentliche Bewertung selbst. Der alte Acceptance-Test erwartete den Abbruch der gesamten Planung. Jetzt prüft er ausdrücklich weiterhin die Ablehnung der Sicherheits-/Trinkwasserbehauptung durch den Validator, zusätzlich unveränderte Provider-Geometrie/-Distanz, `reviewedBy: application` und Abwesenheit der Behauptung im gesamten öffentlichen Ergebnis. Bestehende entsprechende Unit-Tests bestätigen diesen Vertrag.

## Routing und echte Fehlerbehebungen

- Bestandsaufnahme: `researchGuidedRoutingAdapter.js` und `researchGuidedRoutingAdapterV2.js` verwenden `foot`; `dynamicResearch/routing.js` und `llmFirstPlanningOrchestrator.js` verwenden `foot` für Hiking/Trailrunning und `bike` für Radfahren. `parseIntent.js` ermittelt Aktivitäten, ruft keinen GraphHopper-Router auf. `hike_rating` ist ein Path-Detail, kein Profil. Alle Route-HTTP-Aufrufe sind im zentralen `routing/graphHopperProvider.js` gebündelt. Der öffentliche Request-Vertrag erlaubt weiterhin nur `foot`/`bike`.
- Neuer zentraler Fallback: Meldet der Provider ein unbekanntes/nicht verfügbares internes Profil, einmaliger Retry mit `foot` bzw. `bike` (Radaktivität oder bekannte Radprofilnamen). Kein Rad→Fuß-Fallback. Ist bereits das kanonische Profil nicht verfügbar, ehrlicher Konfigurationsfehler, kein identischer Retry. Der aktuelle reguläre Flow fragt schon kanonische Profile an; der Alias-Fallback ist defensive Unterstützung interner/künftiger Aufrufer.
- GraphHopper snappt grundsätzlich selbst. Bei `PointNotFoundException`/„Cannot find point“ genau ein Retry mit dokumentiertem `snap_preventions: []`, um Standard-Ausschlüsse beim Snapping aufzuheben. Profil-Zugangsregeln bleiben wirksam. Keine erfundenen Point-Hints, Wegpunkte, Zugänge oder Geometrie; unveränderte Quellkoordinaten.
- Recovery akzeptiert nur vom Provider gelieferte `snapped_waypoints` mit passender Anzahl und höchstens 100 m Abstand je Punkt, passend zur bestehenden Research-Wegpunktgrenze. Fehlende/zu weit entfernte Snaps bleiben Fehler. Normale erfolgreiche Antworten gehen weiterhin unverändert an die bestehenden Adapter-Validatoren, damit deren Wegpunktdiagnosen und echte Korrekturen erhalten bleiben.
- Profil-/Snap-Recovery: höchstens drei Dispatches insgesamt, ein gemeinsames ursprüngliches Timeout/Abbruchsignal; vorhandene Transport-/Tagesbudgets greifen pro Dispatch. Budgetfehler werden unverändert weitergereicht. Keine Retries auf HTTP 401/403/429/5xx, Coverage-Grenzen oder fehlende Verbindungen.
- Echter bisheriger Klassifikationsbug: `ConnectionNotFoundException` und „Connection between locations not found“ wurden als ungültige Parameter behandelt. Jetzt `route_not_found`; Coverage- und Punktfehler haben feste, hilfreiche Texte ohne rohe Provider-Daten.
- Echter App-Fehlerpfad-Bug: `llmFirstPlanningEndpoint.js` behandelte `RouteError(configuration_missing/routing_rate_limited/route_not_found)` als internen Fehler. Jetzt vorhandene öffentliche Codes `feature_unavailable` (503), `rate_limited` (429), `research_no_acceptable_route` (422). Direkter Route-Endpunkt liefert für nicht routbare Punkte einen klaren 422-Fehler. Keine Mock-/Ersatzroute nach Providerfehlern.
- Neue **synthetische**, ausdrücklich nicht live aufgezeichnete Yosemite-/Stubaital-Fehlerfixtures und 41 Regressionstests: Profile, Start/Ziel, Coverage, getrennte Graphen, beide Retry-Reihenfolgen, maximale Versuche, Snap-Belege/-Abstände, Rad/Loop/Alternativparameter, Timeout, Abbruch, Budgetfehler und öffentliche Fehler/Privacy.
- Dokumentationsbasis: [GraphHopper POST Routing](https://docs.graphhopper.com/openapi/routing/postroute), [GraphHopper Snapping-Parameter](https://github.com/graphhopper/graphhopper/blob/master/docs/web/api-doc.md). `snap_preventions` filtert Snap-Kandidaten; es erzeugt keine neuen Wege oder Zugangsrechte.

## Checks

Alle lokalen Checks ohne Provider-/Datenbankcredentials; kein `.env` gelesen. Gelockte Dependencies ohne Lifecycle-Scripts installiert.

- `npm run build`: 548 JavaScript-Dateien geprüft, keine Fehler.
- `npm test -- --test-concurrency=2 --test-reporter=tap`: 2.270 Tests, 2.252 bestanden, null fehlgeschlagen, 18 erwartete Opt-in-Skips.
- `node --test backend/quality-gates/routeAcceptance.test.js`: 10/10 bestanden; außerdem gemeinsam mit Composition-/Recovery-Suites 62/62 vor den letzten fünf ergänzenden Recovery-Tests.
- `node --test backend/test/graphHopperRecovery.test.js`: 41/41 bestanden.
- `node backend/scripts/configure-research-app.js --check`: bestanden, keine Credentials gelesen.
- `zsh scripts/test-release-artifact-verifier.sh`: 60 isolierte synthetische Fälle plus stale-report recovery bestanden. Ein temporärer PATH-Wrapper leitete ausschließlich dessen hart codierte `mktemp`-Pfade vom System-Tmp in den vereinbarten Task-Cache um; keine Repo-Scriptänderung, kein echter iOS-Build oder Signing-Vorgang.
- `git diff --check`: bestanden. Gesamter Diff manuell auf Scope, Fehlerpfade, Limits, Assertions und fehlende Secrets geprüft.
- Temporäre Logs, npm-Cache und Verifier-Artefakte liegen nur im vereinbarten Task-Cache und werden beim Abschluss entfernt.

## Offen / nächster Schritt

- Ohne freigegebenen Live-Test lässt sich **nicht** feststellen, welche Profile der konkrete GraphHopper-Tarif wirklich enthält, ob Yosemite/Stubaital mit aktuellen Providerdaten routbar sind oder ob deren konkreter Fehler durch einen Snap-Retry behoben wird. Die Fixtures modellieren die genannten Fehlerbilder; sie belegen keine Live-Abdeckung oder routbare Route.
- Eine unbekannte Region, fehlende Wege, Zugangsbeschränkungen und ein fehlendes kanonisches Profil können weiterhin ehrlich scheitern. Größeres Snapping wird nicht als Lösung verkauft; gegebenenfalls muss der Nutzer einen nahen kartierten Einstieg wählen.
- PR gegen `main` als Draft; erst nach Review und den separat autorisierten Live-Prüfungen Launch-Freigabe beurteilen. Kein Merge/Deploy durch diesen Task.
- Fortsetzen: Branch frisch fetchen, lokalen Stand erhalten, diese Datei und Diff lesen. Der parallele UI-Branch `claude/trailbuddy-redesign` gehört nicht zu diesem Checkpoint.
