# Sign-ups by source

Goal: see for free which source and first page lead to launch-list sign-ups.

- `visit.js` (all pages) works out the source (campaign parameters, referring host, or direct) and the first page. It hands both on in the address of the clicked link and cleans the address on arrival. Nothing is stored on the device.
- A successful sign-up is counted as a Vercel page view of `/signup/<source>/<first page>/<language>-<form>`. It replaces the custom event, which the free plan cannot report (HTTP 402). Brevo receives the same three fields as before; the unused `BREVO_SOURCE_FIELD` is gone.
- Both privacy pages describe the first page and the link parameter. The owner reviews this text.
- Read it with the Vercel page-view query, filter `startswith(requestPath, '/signup/')`, grouped by `requestPath`. Ignore `/signup/qa-test/…` (one labelled test on 14 December 2026, which showed that the free plan reports such paths).

Limits: counts submitted forms, not confirmed addresses (Brevo has that total). Source is lost on reload after following an internal link, on a return visit, and with script blockers. Those count as `unknown` or `direct`, or not at all. Total page views rise by one per sign-up.

Checks on 15 December 2026: fresh build identical to `site/`; `check_site.py` passed for 14 pages; Chrome with intercepted requests: search → guide → homepage, German guide → hub → guide → homepage, direct, `utm_source`, language switch, new tab, invalid parameter, blocked script (sign-up still works). No email address in any analytics request, no script errors.

Next: after the merge, confirm `/visit.js` is live and the sign-up form works.
