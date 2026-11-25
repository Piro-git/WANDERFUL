# German landing page

- Goal: provide a full German landing page and a clear, accessible language switch; avoid implying that the English guide has a German translation.
- The site generator now builds `/de` from the complete landing page with German copy and localized interactive examples. The article links explicitly to the German homepage. The switch remains visible on small screens.
- Checks: `python3 make_site.py site`, `python3 tools/check_site.py site`, `node --check` on the generated German script, and `git diff --check` passed.
- Browser checks: Playwright with installed Chrome at 1440×900 and 390×844 verified EN→DE→EN, the multi-day preview, German invalid-email feedback and no page errors. The local server mapped /de to /de.html. Brevo’s hosted confirmation flow was not tested. Review copy and deploy through the normal main-branch workflow after approval.
- Second review corrected remaining English accessibility descriptions and the German footer language link. Chrome checks at 1440, 390 and 320 pixels exercised all nine route-preview combinations, all three research examples and simulated signup-service failure; no page errors or horizontal overflow occurred. Actual Brevo submission remains untested.
- Integrated the full translation with the published SEO guides and translated the updated route methodology and guide links. The German homepage keeps its existing canonical URL and sitemap entry.
- Release checks verified a fresh build of all 22 files, all seven sitemap entries, German script syntax and matching route geometry, ascent and time. Chrome passed EN → DE → EN at 320, 390, 960 and 1440 px, all nine route combinations, three research tabs, German form validation and the companion-guide link.
