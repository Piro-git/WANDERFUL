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
