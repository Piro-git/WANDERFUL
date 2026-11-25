# Wanderful landing page SEO

- Branch `codex/landing-seo`
- Status — source ready for review and Google DNS record published. Production hosting and Google account verification pending.
- Baseline — current `origin/main` plus the existing `codex/landing-trail-buddy` website source. The live homepage and privacy page matched the existing site's generated files before this change.

## Changes

- Added a descriptive iPhone route planner title and description, clearer opening copy, and `WebSite` JSON-LD using the Wanderful name.
- Added self-referencing canonicals to the support and legal pages. The live sitemap already lists the four canonical URLs and `robots.txt` advertises it.
- The hosted build extracts the three trail photos into crawlable JPEG URLs and lazy-loads them. The HTML preview still packages the original photos. Alt text, dimensions and credits are preserved.

## Checks

- Rebuilt with `python3 wanderful-landing-trail-buddy/make_site.py wanderful-landing-trail-buddy/site` using the existing Nunito font stylesheet cache.
- Checked generated titles, description, all four canonicals, sitemap, robots, JSON-LD, JPEG byte identity and JavaScript syntax. Initial HTML gzip size fell from 863,681 to 534,386 bytes in the same local test.
- Live HTTPS checks returned 200 for all sitemap pages and both discovery files, 308 for the `www` host, and 404 for an unknown path. The new build has pending production verification.

- GitHub Actions did not start the backend fixture job because of an account billing or spending-limit error. The two Vercel preview builds were skipped by their ignored-build rules.
- The exact Google verification TXT record is published at the apex and resolves on both authoritative Vercel nameservers, Google Public DNS and Cloudflare DNS.

## Remaining

1. Review the draft PR. The landing page's Vercel project currently serves a separate site branch. Coordinate enabling its reviewed Git production path from `main` and check the domain serves the new title, canonical links and images.
2. In the Google account that requested the TXT record, select **Verify** for the [getwanderful.app Domain property](https://search.google.com/search-console?resource_id=sc-domain%3Agetwanderful.app).
3. Submit `https://getwanderful.app/sitemap.xml` in **Sitemaps** and inspect the homepage using **URL Inspection**. Request indexing after the new build is live.
