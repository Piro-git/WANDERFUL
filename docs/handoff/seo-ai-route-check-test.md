# AI route check guide: measured test of 24 AI answers

Branch `codex/seo-ai-route-check-test`. Draft PR, waiting for the owner (one of the first two SEO PRs, and the page names and judges two AI assistants). Not merged.

## Why

Queue row 1 of `docs/seo/keyword-plan.md` (branch `codex/seo-ops`): Google crawled `/ratgeber/ki-wanderroute-pruefen` on 5 December 2026 and left it out of the index. Hypothesis from the brief: the page asked "can AI plan a hike" but showed no AI answer, and its German examples (Springfield, Yosemite) were carried over from English.

## Evidence (`wanderful-landing-trail-buddy/evidence/ai-route-check/`)

- `prompts.json`: twelve prompts, committed before the first run (commit 5e7ee44). Six German (Bad Schandau, Hallstatt, Engelberg), six English (Edale, Keswick, Harpers Ferry); each place one distance-and-climb loop and one back-by-a-set-time loop.
- `run_assistants.py`: asks each prompt once to Claude Sonnet 5.5 (Claude Code CLI, no tools) and GPT-6.2-sol (Codex CLI, web search, apps, plugins, shell and subagents off). `answers/` holds all 24 answers with date and any tool calls (only empty MCP resource listings).
  - Discarded: a first GPT run where the model used curl to search the web, and a test call where it used the Komoot app connector. Both are described in the script and on the page.
- `waypoints.json`: stops copied by hand from each answer; OSM features found with Overpass where Nominatim failed are recorded with their OSM ids.
- `measure.py`: `lookup` (Nominatim), `route` (BRouter, hiking-mountain and shortest), and offline report with verdicts; writes `results.json`.
  - Rules changed twice after first results, both noted in the docstring: the "same name, far away" radius (half → whole claimed length) and adding the shortest profile (one road-walking loop came out 4 km long on the hiking profile). Both changes favour the assistants.
- Result: 24 answers: 11 hold, 5 fit but one figure off, 6 miss (all Claude), 2 unclear. German subset: Claude 1/1/3/1, GPT 4/2/0/0. English: Claude 3/0/3/0, GPT 3/2/0/1.

## Page changes

- Both language versions rewritten: short answer, results table for their six prompts, totals for all 24, where answers missed, five-minute check (four steps), how to ask, method and limits. German access example now uses the Nationalpark Sächsische Schweiz Wegegebot and closure list (opened 15 Dec 2026); English keeps the Yosemite closure example, shortened.
- New titles and descriptions, modification date 2026-12-15 in `make_site.py`.
- Loop guides (DE/EN): the existing link sentence to this guide now describes the test.
- `content.css`: blockquotes in sections use the example style; `table.wrap` lets sentence cells wrap so the three-column table fits 390 px.

## Checks

- `python3 make_site.py site`: a fresh build matches the committed `site/`.
- `python3 tools/check_site.py site`: 14 pages pass.
- Both pages viewed at 390 px in headless Chrome (inside a 390 px frame, because headless windows cannot be that narrow), dark appearance. Light appearance not viewed.
- Every figure on the page comes from `python3 measure.py` (offline). Routes are calculated, not walked.

## Pre-merge checks (2026-12-16, owner said "mergen")

- Merged current `origin/main` (07624a8) into the branch; no conflicts.
- Branch: a fresh `make_site.py` build matches `site/`; `check_site.py site` passes 14 pages.
- `origin/main`: a fresh build matches `site/`; `check_site.py site` passes 14 pages. The branch adds no failure.

## For the reviewer

- Recalculate: `cd wanderful-landing-trail-buddy/evidence/ai-route-check && python3 measure.py`.
- Judgement calls to look at: which answer stretches are "vague", the two "unclear" answers, and stop coordinates taken from Overpass (Stone Fort uses the top of the Stone Fort Trail; Overlook Cliff is an information board on the Overlook Cliff Trail).

## Next

Merged on the owner's "mergen" (2026-12-16). Next: IndexNow, request indexing for the German URL, recheck after 7, 14 and 28 days. Queue row 2 (ChatGPT prompts) should not reuse this table.
