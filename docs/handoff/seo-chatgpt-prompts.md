# ChatGPT prompts for hiking: loose vs precise prompt test

Branch `codex/seo-chatgpt-prompts`. Draft PR to main. Queue row 2 of `docs/seo/keyword-plan.md` (branch `codex/seo-ops`). Not merged.

## Pages

- New pair: `/ratgeber/chatgpt-prompt-wanderung` (`chatgpt-prompt-wanderung.html`) and `/guides/chatgpt-hiking-prompts` (`chatgpt-hiking-prompts.html`). Entered in `GUIDES` in `make_site.py` (published and modified 2026-12-17) and in `guide_pairs` in `tools/check_site.py`.
- Sections: short answer · prompt to copy and what each part does · loose vs precise test (table for the page's own language, totals for all 16) · where the precise prompt did not help · variants (set time, train, true loop) · what no prompt can fix · method.
- Links to the new pair: check guides (DE/EN, "how to ask" section) and loop guides (DE/EN, sentence after the AI test link). Hubs list it automatically. Link-only changes: modification dates of those guides unchanged. The Komoot/AllTrails guides were not touched (owner-only beyond links on existing words).

## Evidence (`wanderful-landing-trail-buddy/evidence/chatgpt-prompts/`)

- `prompts.json`: four wishes (Titisee, Berchtesgaden, Hathersage, Betws-y-Coed), each as a loose and a precise prompt, and the scoring rules. Written 2026-12-17 before the first run (commit 24f3ace holds prompts, rules and the Claude answers).
- `run_assistants.py`: same setup as the AI route check (Claude Sonnet 5.5 via Claude Code CLI without tools; GPT-6.2-sol via Codex CLI with web search, apps, plugins, shell and subagents off). The first GPT attempt failed on a Codex usage limit and returned no answers; GPT was asked at 12:25 UTC once the limit reset. `answers/` holds all 16 answers.
- `waypoints.json`, `places.json`, `routes/`, `measure.py`, `results.json`: as in the route check; `python3 measure.py` (offline) reprints every figure on the pages.
- Result: loose 8 answers: 6 routable, 4 start at the station, 1 gives distance and ascent, 0 with both figures in tolerance, 3 meet the wish. Precise: 8, 8, 8, 5, 5 (GPT 4 of 4, Claude 1 of 4).

## Judgement calls for the reviewer

- "Approx" stops: Kirchleitnkapelle placed on the Kirchleitnweg path, Leadmill Bridge at the hamlet Leadmill (both noted in `waypoints.json`). Not counted as "not found".
- Not found by name: Seepromenade Titisee, Sir William Hotel, Ancaster Memorial, Llyn Elsi dam (left out of routing). Southern tip of Llyn Elsi = southernmost point of the lake outline. Pfarrkirche Schönau = church Mariä-Sieben-Schmerzen in Unterschönau. North Lees Hall = OSM house "North Lees". St Michael's Hathersage = way/238431676.
- Loose answers without stops: Claude Titisee ("no route to check") and GPT Titisee (turnaround "after about 2 km", "unclear").
- Out-and-back measurement of the Malerwinkel and Llyn Elsi loose answers (only the lake/viewpoint is named); their verdict depends on the start (Königssee, 4 km from the station) or on time, not on the exact length.
- The page names Claude and GPT and reports that Claude missed more often. That compares assistants, so the playbook may route it to the owner.

## Checks (2026-12-17)

- `python3 make_site.py site`; a fresh build into an empty folder matches `site/`.
- `python3 tools/check_site.py site`: 16 pages pass.
- Both new pages viewed at 390 px in headless Chrome (390 px iframe, dark appearance). Row headers in the comparison table hyphenate on phones ("Berch-tesga-den"); readable. Light appearance not viewed.

## Next

Review agent checks the PR; then merge per the gate or the owner. After merge: IndexNow and request indexing for both URLs.

## Update 2026-12-22

- Fixed agent review finding 1: the German lead said "um 18 km", now "um 18,6 km" (29.2 − 10.6 km; EN "more than 18 km" stays). Nothing else in the text changed; finding 2 (optional) left as is.
- Merged `origin/main` (no conflicts) and rebuilt `site/`; the two new pages now load `/visit.js` (sign-up source count, PR #91) like the other guides.
- Checks: build reproduces `site/`, `check_site.py` passes (16 sitemap pages), `measure.py` reprints 10.6 vs 29.2 km, both pages viewed at 390 px (dark).
- Held by the SEO lead (`HOLD: #103`) until the index check on 2027-01-06.
