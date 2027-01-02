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

## Gesperrt für diesen Swarm

Der Thread „Wanderful Wanderrouten“ arbeitet an Oberfläche, Routen und Buddy-Chat
(`codex/buddy-chat`, `codex/planning-ux-build`). Ihm gehören `TrailMind/**`,
`TrailMindTests/**`, `TrailMindUITests/**`, `backend/src/**` samt Tests dazu, die
Arbeitskopien `planning-ux-build` und `hiking-phase40`, das iPhone und Xcode.
Ausnahme: A4 ändert nur die Preiszahlen in den unten genannten Dateien.

## Aufträge

| Nr. | Auftrag | Branch | Eigene Dateien | Status |
|---|---|---|---|---|
| A1 | Öffentliches Backend: Ablauf der Umschaltung, fehlende Einstellungen, Migration 011 | `codex/launch-backend` | `docs/release/PUBLIC_LANE_CUTOVER_PLAN_V1.md`, `backend/scripts/check-public-lane-config.js` mit Test, `backend/config.example.env` | läuft |
| A2 | Wanderplanung in Produktion: Kartendaten, Wegdienst, Kontingente, Kosten | `codex/launch-hiking-hosting` | `docs/release/HIKING_PRODUCTION_V1.md` | läuft |
| A3 | Datenschutz, Einwilligung, Nennung der Quellen | `codex/launch-privacy` | Datenschutz- und Hilfeseiten der Website, `APP_STORE_SUBMISSION_V1.md` Abschnitt 3 | läuft |
| A4 | Store-Eintrag: Texte, Altersfreigabe, Prüfhinweise, Preis 49,99 € | `codex/launch-store-pack` | übriges `APP_STORE_SUBMISSION_V1.md`, `APP_STORE_START_DE.md`, `LAUNCH_V1_SCOPE_2026-11.md` (Preise), `TESTFLIGHT_ACCEPTANCE_V1.md`, `scripts/app-store-copy.py` mit Test, `superwall/tests/pricing.test.mjs`, Preiszahlen in `UITestLaunchSupport.swift`, `Wanderful.storekit`, `StoreKitCatalogTests.swift`, `TrailMindCriticalPathUITests.swift` | läuft |
| A5 | Archiv, Signierung, Upload zu TestFlight | `codex/launch-archive` | `docs/release/ARCHIVE_VERIFICATION.md`, neues Skript unter `scripts/` | läuft |
| A6 | Unabhängige Prüfung mit dem Blick von App Review (nur lesen) | keiner | keine | läuft |

Danach: Screenshots vom abgenommenen Stand, vollständige Tests auf dem
zusammengeführten Stand, Gegenprüfung durch ein anderes Modell.
