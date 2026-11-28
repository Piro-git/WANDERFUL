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
- Merge review for PR #63: `origin/main` was already an ancestor. A clean regeneration matched `site/` byte for byte. The sitemap validated against the sitemap XSD with 13 URLs. JSON-LD types and references, reciprocal language alternates, assets, anchors, 404 `noindex` and the IndexNow dry run passed. The checker now catches broken 404 recovery links and invalid JSON-LD contexts. Both hubs are listed in `llms.txt`.
- The local browser served both homepages, all six guides, both hubs and the bilingual HTTP 404. CSS loaded and these pages fit 320, 390 and 1440 px. The hub language switch worked. The three legal/support pages and their CSS matched `main` byte for byte. The privacy page has pre-existing overflow at 320 px and fit at 390 px.
- Hosted Actions did not start due to billing. The local release workflow passed: backend syntax for 586 files, 2,446 fixtures passed with 18 opt-in skips, 10 route contracts, deployment config, and 60 release-verifier cases plus recovery. The Vercel preview required authentication. Verify the extensionless hubs, branded HTTP 404 and cache headers on production after the Git merge builds.

## Next

- After merge: verify live matches `main`, run `/usr/bin/python3 tools/indexnow.py --submit`, request indexing of `/guides` and `/ratgeber` in Search Console, and check the guides in Google's Rich Results Test.
- Still with the owner: Brevo `SIGNUP_SOURCE` attribute, Bing Webmaster Tools import.
- Then: the AI route-accuracy study.
