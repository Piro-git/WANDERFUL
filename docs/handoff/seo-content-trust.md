# Wanderful SEO guides

- Branch `codex/seo-content-trust`
- Release is tracked in PR #57
- Goal is to make the hiking guides and landing-page claims useful and verifiable

## Completed

- Search Console URL Inspection on November 25, 2026 reported the then-live English homepage, German homepage and loop guide as submitted and indexed. The six-URL sitemap was processed with zero errors.
- The loop guide explains how to compare a saved Eibsee route against a starting point, distance range and climbing limit. It identifies the BRouter calculation, OpenStreetMap paths, moving-time method and local sources. Both homepages explain what AI interprets and what the router calculates.
- The companion guide at `/guides/check-ai-hiking-route` covers place ambiguity, access and finish time. It links to the loop guide and is reachable from the loop guide and homepage. It has its own canonical URL and sitemap entry.
- The Springfield example injects two same-name matches near 39.8° N, 89.6° W and 44.0° N, 123.0° W into the GraphHopper response parser and verifies `geocoder_ambiguous`. The Yosemite example compares the park map with its August 29 to November 2, 2022 closure record. The Eibsee example reproduces 119 minutes moving and 159 minutes including the example stops and buffer.

## Checks

- The static site validator passed all seven sitemap URLs, canonical URLs, internal links, assets and reciprocal language links. All 22 site files match a fresh build.
- Chrome checked the companion guide at 320, 390 and 1440 px and exercised section links, the homepage link, the links between articles and the iPhone waitlist link.
- The release-review workflow on GitHub previously stopped before running tests because of the account’s billing or spending limit. The site checks and example verification ran locally.

## Release verification

Confirm that GitHub main and the production Wanderful site agree. Verify the new guide and updated sitemap by fetching their production URLs. Use the Search Console URL Inspection report to distinguish discovery from confirmed indexing.
