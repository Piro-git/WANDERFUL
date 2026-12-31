# Website: der neue Buddy

- Branch: `codex/site-new-buddy`, Basis `main` (95be9a6)
- Status: fertig, als Entwurf. Geht mit der Zusammenführung nach `main` live.
- Auftrag vom 31.12.2026: Die Website soll den neuen Buddy zeigen, wie die App auf `codex/planning-ux-build`.

## Was geändert ist

- `index.html` (Englisch, daraus entsteht `de.html`): Buddy im Kopfbereich, in den Sprechblasen, in der Recherche-Karte mit Lupe, im Höhenprofil und in der Schlussszene. Beim Antippen winkt und hüpft er, der Vogel fliegt kurz auf; bei „Bewegung reduzieren“ bleibt er stehen.
- Neben „Bald im App Store“ steht das neue App-Symbol.
- Teilen-Bilder `social/og-de.jpg` und `og-en.jpg` neu, der harte linke Bildrand ist weg.
- Ein loser Schneefleck neben dem rechten Berg der Schlussszene sitzt jetzt auf dem Gipfel.
- Das Wanderful-Logo (Berge mit Sonne) und alle Texte sind unverändert.

Die Zeichnung stammt aus `docs/design/mascot/svg` auf `codex/planning-ux-build`.

## Prüfungen

- `python3 make_site.py site` und `python3 tools/check_site.py site`: ok
- In Chrome angesehen: 1280 und 390 Pixel breit, Kopfbereich, Recherche, Packliste, Sprechblase, Schluss

## Nächster Schritt

Nach der Freigabe zusammenführen. `codex/seo-loop-start-time` ändert andere Seiten und stört sich nicht daran.
