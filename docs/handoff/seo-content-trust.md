# Wanderful SEO content review

- Branch `codex/seo-content-trust`
- Status is ready for copy review
- Goal is to strengthen the hiking guide and landing-page claims with visible route evidence

## Completed and decisions

- On November 25, 2026, Search Console URL Inspection reported the live English homepage, German homepage and loop hiking guide as submitted and indexed. The Impressum was discovered and awaiting indexing. Google reported the support and privacy URLs as unknown. The six-URL sitemap was processed with zero errors.
- The guide now identifies its publisher and demonstrates how to compare a route against an explicit start, distance range and climbing limit. It describes the saved BRouter calculation on OpenStreetMap paths and the moving-time estimate. It links to local information and the German Alpine Club.
- Both homepages now describe what AI interprets, what the routing engine calculates, and what hikers should check before setting out. The English homepage links directly to the guide’s route checklist.
- The existing guide answers how to plan a loop. A companion guide can answer why AI-generated routes go wrong, using reproducible examples of an ambiguous start, stale access data and a misleading moving-time estimate.

## Checks

- The static site validator passed all six sitemap URLs, canonical URLs, internal links, assets and reciprocal language links.
- A fresh build matched all 21 checked-in site files. The Eibsee example still uses the existing route geometry and statistics.
- Chrome checks passed at 320, 390 and 1440 px for the guide and verified the map, byline, methodology jump, homepage checklist link and German trust section.
- This content update did not exercise the iOS app or backend.

## Remaining and next action

Review the copy in the draft pull request before publishing it. The URL Inspection results apply to the live pages as they appeared before this branch.
