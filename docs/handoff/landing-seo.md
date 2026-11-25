# Wanderful landing page SEO

- Branch `codex/landing-seo`
- Status — English homepage ready for review in PR #55. Google verified the domain property and processed the live sitemap. Production release is pending.
- Baseline — current `origin/main` with the existing `codex/landing-trail-buddy` website source. The live homepage and privacy page matched that branch's generated files before this change.

## Changes

- The English homepage targets **AI Hiking Route Planner for iPhone** in its title, description and hero. A visible example prompt leads to the existing Eibsee loop demo. The checked-in BRouter fixture uses mapped OpenStreetMap paths for 7.3 km and 99 m of climbing. Moving time is an estimate.
- The hosted build includes `WebSite` JSON-LD for the Wanderful name and self-referencing canonicals for the homepage, support and legal pages.
- The hosted build extracts the three trail photos into crawlable JPEG URLs and lazy-loads them. The preview source embeds the original photos and preserves alt text, dimensions and credits.

## Checks

- The site generator reproduced all 17 deployment files byte for byte. Verified the title, description, canonical, sitemap, crawlable prompt, route data and JavaScript syntax. The earlier photo change reduced initial HTML gzip size from 863,681 to 534,386 bytes in a like-for-like local test.
- Playwright in Chrome checked 1440, 375 and 320 px. The hero link reached the route example, the map drew the Eibsee loop, and switching to Run changed the route and geometry. No console errors or horizontal overflow were observed.
- The live homepage and all four sitemap URLs return HTTP 200. The `www` host permanently redirects to the apex domain. Google has indexed the live homepage.
- Submitted `https://getwanderful.app/sitemap.xml` to the [Domain property](https://search.google.com/search-console/sitemaps?resource_id=sc-domain%3Agetwanderful.app). Search Console shows Success. Its API confirms it fetched the sitemap, found four URLs and reported zero errors or warnings.
- GitHub Actions reported that an account billing or spending-limit issue blocked its fixture job before execution. The local equivalent exposed one trailing space in the font license. The release correction removes it and makes Vercel compare the site directory against its last successful build for the branch. A first build runs when there is no previous commit. This configuration lives only in the landing site.

## Remaining

1. Review PR #55 and confirm the Git-based production release path for the landing site. The live site still serves the old homepage title. Run the same release checks locally if hosted Actions is unavailable, then verify the deployed title, canonical and example copy after release.
2. After the release, request a homepage recrawl through Search Console URL Inspection.
3. Add the localized German homepage next. Add a loop-hike guide as a separate page when it offers a useful worked example. Link each page internally and add its canonical URL to the sitemap at publication.
