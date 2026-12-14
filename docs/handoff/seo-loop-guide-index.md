# Loop guide: back into the Google index

Branch `codex/seo-loop-guide-index`. Ready for owner review. Not merged.

## Why

URL Inspection on 14 December 2026 reports `/guides/plan-a-loop-hike` as "Crawled - currently not indexed" (last crawl the same day). It was indexed on 30 November. Robots, canonical, fetch and indexing permission are all fine, so no technical cause was found. Google gives no reason for this status. Working hypothesis: the page offered mostly general advice and little that other hiking guides lack.

## Change

- Both loop guides gain a walking-time table (German Alpine Club rule applied once to the whole loop) and a comparison of four BRouter routes from one Eibsee start, including the share of each route that repeats.
- New lead, contents links, meta description, modification date and table styles.
- `route-maps/compare_loops.py` recalculates every figure in both tables.

## Checks

- `python3 make_site.py site`: a fresh build matches the committed `site/`.
- `python3 tools/check_site.py site`: 14 pages pass, on this branch and on `origin/main`.
- Viewed both languages at 390 px and English at 800 px in Chrome, dark appearance. Light appearance was not viewed.
- The routes are desk calculations. Nobody walked them for this guide.

## Next

Owner review and merge. Afterwards request indexing for the English URL in Search Console and recheck after 7 and 14 days. Whether the change restores indexing is open.
