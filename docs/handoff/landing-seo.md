# Wanderful landing page SEO

- English release — PR #55 merged to `main`. Vercel served the updated English title from the merge commit.
- Next release — branch `codex/seo-de-loop-guide` starts from the released English site and adds the German homepage, the first guide and repeatable SEO checks.
- Google verified the domain property and processed the baseline live sitemap. It returned four URLs with zero errors.

## Pages and reporting

- `/` targets **AI Hiking Route Planner for iPhone**. The hero links to a visible prompt and the mapped Eibsee example.
- `/de` introduces the product in German and links to the existing English launch list. The English and German homepages have self-referencing canonicals, reciprocal language links and an English default.
- `/guides/plan-a-loop-hike` explains how to choose a start, set distance and climb targets, and compare a mapped route against those constraints.
- Both new pages use the checked-in 7.3 km Eibsee loop with 99 m of climb. Its moving time is an estimate. Source attribution is shown with the map.
- The build uses bundled Nunito fonts. `tools/check_site.py` verifies page metadata, sitemap entries, internal links, assets and language links. `tools/seo_brief.py` reads recent finalized search data through the local read-only MCP and reports when results are empty.

## Verification

- All 21 hosted files reproduce from the source and bundled fonts. The checker validated six sitemap pages. The map image and path on the new pages match the source fixture.
- Playwright in Chrome verified the English-to-German switch, guide link, loaded route image and launch-list CTA at 1440, 390 and 320 px. No horizontal overflow or console errors appeared. The 390 px check used dark mode.
- The pre-release Search Console brief returned zero sitemap errors and no finalized performance rows through 2026-11-22.
- Before the English release, the local equivalent of the skipped GitHub Actions workflow passed 2,446 backend tests plus route acceptance, deployment configuration and release verifier checks. 18 opt-in fixture cases were skipped. Hosted Actions reported an account billing or spending-limit issue before executing.

## Release and follow-up

Merge the new pages through Git after preview verification. Confirm the production site serves both canonical URLs, the updated six-URL sitemap and the English and German alternates. Refresh the sitemap in Search Console and request URL inspection for the updated pages after release. Use the brief next time data is available to choose a distinct guide topic.
