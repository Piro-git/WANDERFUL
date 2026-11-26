# Wanderful SEO: German guides and AI comparison page (days 4–14, part 1)

- Branch `codex/seo-guides-de-compare`, started from `main` at 97ddc17
- Goal: target German searches with full German guides, and give people comparing Komoot and AllTrails AI features a sourced page

## Completed

- German versions of both guides: `/ratgeber/rundwanderung-planen` and `/ratgeber/ki-wanderroute-pruefen`. All figures, dates and sources match the English originals.
- New comparison page in English and German: `/guides/komoot-alltrails-ai` and `/ratgeber/komoot-alltrails-ki`. Claims about Komoot come from its February 2026 newsroom release and its features and Premium pages. Claims about AllTrails come from its April 2026 press release, and about Peak from TechCrunch's May 2025 report. Unstated details are labelled as unstated. Wanderful is labelled as coming soon.
- Every guide pair names the other as its language version. The German homepage now links to the German guides. Both homepage footers link to the comparison page. The sitemap lists 11 URLs.
- `check_site.py` verifies the guide pairs, their language alternates and links, and that the German homepage no longer links to English guides.

## Checks

- `make_site.py` and `check_site.py` passed, and a fresh build matched `site/` byte for byte.
- Chrome rendered the four new pages at 390 px and 1440 px, in light and dark mode, without horizontal overflow.
- The automated fetcher got HTTP 403 from the Komoot help centre and AllTrails product pages, and Chrome got bot challenges. Their in-app planning claims rely on the pages listed above, not on help-centre articles.

## Next

- Owner review of the comparison wording. Ideally check the Komoot ChatGPT flow and AllTrails in Claude in real accounts.
- After merge: run `/usr/bin/python3 tools/indexnow.py --submit` and request indexing for the four new URLs in Search Console.
- Then: the "Can ChatGPT plan a hike?" accuracy study.
