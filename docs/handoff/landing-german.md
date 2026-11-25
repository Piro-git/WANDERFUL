# German landing page

- Goal: provide a full German landing page and a clear, accessible language switch; avoid implying that the English guide has a German translation.
- The site generator now builds `/de` from the complete landing page with German copy and localized interactive examples. The article links explicitly to the German homepage. The switch remains visible on small screens.
- Checks: `python3 make_site.py site`, `python3 tools/check_site.py site`, `node --check` on the generated German script, and `git diff --check` passed.
- Remaining: visually exercise desktop and mobile language switching, demo controls and signup in a browser; Playwright was unavailable in this environment. Brevo's hosted confirmation flow was not tested. Review translated copy and deploy through the normal main-branch workflow after approval.
