# Wanderful SEO foundation, part 2: structured data, guide hubs and crawl hygiene

- Branch `codex/seo-foundation-2`, started from `main` at c6cf50c (after PR #62)
- Goal: technical SEO the owner does not have to do by hand, with no outreach

## Completed

- Article and BreadcrumbList structured data on all six guides. Headline equals the H1, dates come from `GUIDES` (published / content last changed), author and publisher are the Wanderful organization. Every page's JSON-LD carries the same WebSite and Organization nodes.
- Guide hubs `/guides` and `/ratgeber`, an hreflang pair listing each language's guides, with CollectionPage and BreadcrumbList data. Linked from both homepage footers ("All guides" / "Alle Ratgeber"), from every guide footer and from a visible breadcrumb above each guide's H1.
- Branded, bilingual `404.html` with `noindex` and links back to both homepages and hubs, instead of Vercel's plain error.
- Sitemap `lastmod` for guides and hubs (13 URLs in total). Other pages have no lastmod because no reliable date exists.
- `llms.txt`: a plain-text site map for AI assistants that states the app is not released yet. Low cost, unproven benefit.
- Browser caching for `/images/*` (1 day, then serve stale while revalidating for a week) and the two stylesheets (1 hour), previously revalidated on every visit.
- `check_site.py` now checks hubs, structured data (headline = H1, dates match sitemap, breadcrumb trail), 404 `noindex`, `llms.txt` URLs and the image cache rule. Mutation tests confirmed the new checks fail on a changed headline, an indexable 404 and a stray `llms.txt` URL.

## Checks

- `make_site.py site` and `check_site.py site` pass.
- Chrome screenshots of the German hub (390 px, light), English hub (1280 px, dark), a guide with breadcrumb (390 px) and the 404 page (390 px, dark) render correctly.
- To verify on the Vercel preview: `/guides` serves `guides.html` next to the `guides/` folder, unknown paths return HTTP 404 with the branded page, and the new cache headers apply.

## Next

- After merge: verify live matches `main`, run `/usr/bin/python3 tools/indexnow.py --submit`, request indexing of `/guides` and `/ratgeber` in Search Console, and check the guides in Google's Rich Results Test.
- Still with the owner: Brevo `SIGNUP_SOURCE` attribute, Bing Webmaster Tools import.
- Then: the AI route-accuracy study.
