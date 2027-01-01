# SEO: latest start time before dark in the loop guides (24 December 2026)

Branch `codex/seo-loop-start-time`, from `origin/main` 95be9a6. Queue 6 and audit finding 4 of
20 December, as `docs/seo/direction.md` (branch `codex/seo-ops`) asks.

## What changed

- Both loop guides have a new section: latest start before dark, month by month, with a turnaround time.
  German starts: Buckow, Monschau, Titisee. British starts: Edale, Keswick, Pitlochry.
- One walking-time rule per page: the Eibsee example now says 2:05 (was "about 2 hr" from a second rule).
- Titles, descriptions, H1, lead and dates of the loop pair updated. One link each from the two check guides.

## Evidence

`wanderful-landing-trail-buddy/route-maps/latest_start.py` recalculates everything from
`evidence/loop-start-times/routes.json` (BRouter, 24 December) into `latest_start.csv`.
Sunset uses the NOAA equations; four values (Buckow and Monschau 1 January, Titisee 15 February,
Edale 15 December) equal the US Naval Observatory to the minute.

## Checks (24 December)

- `python3 make_site.py site` reproduces the committed `site/`; `python3 tools/check_site.py site` passes
  on the branch (14 sitemap pages) and on `origin/main`.
- Both pages viewed at 390 px (dark): tables fit.

## Open

Routes are calculated, not walked. The German guide still shares its structure, the Eibsee comparison
and the Schneverdingen test with the English one.

## 29 December: review finding fixed

Agent review of 6e5f3d9 (dead end in the Edale loop, short stubs on the others). Via points moved onto
the through path on all six loops, Pitlochry start moved about 350 m to where the circuit begins, routes
recalculated with BRouter on 29 December. No out-and-back left beyond one 39 m stub (Monschau); repeated
distance 0 to 72 m per loop (before: up to 978 m). All tables, examples, turnaround and break figures
updated in both languages. Edale is now 9.0 km and still passes Mam Tor and Hollins Cross.

## 31 December: broken source link fixed

Agent review of f7c3f8b: the BRouter source link in both loop guides gave a certificate warning.
It now points to `https://brouter.de/brouter-web/` (answers 200). No other content change, dates unchanged.
Build reproduces `site/`; `check_site.py` passes on the branch and on `origin/main` (95be9a6);
both pages viewed at 390 px (light).
