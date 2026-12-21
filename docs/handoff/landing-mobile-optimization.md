# Task handoff

- Task / branch: landing page mobile optimization / `codex/landing-mobile-optimization`
- Status: ready for review
- Last writer: local; active
- Goal: make getwanderful.app work better on phones, where most people looking for an iPhone app arrive.

## Completed and decisions

- Removed the browser's default 8 px body margin. It framed every section of the homepage with a beige border on all screen sizes.
- Phones (≤ 720 px): sticky bottom bar "Wanderful for iPhone · Coming soon · Get notified". It appears once the hero form has scrolled away, hides while a sign-up form or the footer is visible and after signing up. Tapping jumps (no smooth scroll: demos above resize while passed and made a smooth scroll overshoot) to the closing form, focuses the email field and tags the sign-up as form `sticky` in the analytics event.
- Tighter hero on phones so the email form fits in the first screen on iPhone 13-size devices (EN form ends around 660 px, DE around 685 px). Smaller headline below 380 px (iPhone SE).
- Shorter scroll: small "Your route" and activity cards put a 64 px illustration beside the text; the four "Before you go" features use two columns. The homepage is about 870 px shorter on a 390 px phone.
- 44 pt tap targets for the language switch and footer links.
- German copy: "Coming soon" → "Bald im App Store" in `german.py`.

## Checks

- `python3 make_site.py site` reproduces the committed `site/`; `python3 tools/check_site.py site` passes.
- Browser checks with Playwright and system Chrome (iPhone 13, iPhone SE, 1280 px desktop, light and dark): no horizontal overflow; bar hidden at the top, shown mid-page, hidden at the closing form and footer, never shown on desktop; tapping it puts the closing form in view with the email field focused and `data-source="sticky"`.
- Not tested on a physical iPhone in Safari (keyboard behaviour after the tap focuses the field).

## Remaining and next action

- Review and merge the PR; merging deploys the site.
- Optional: check the bar on a real iPhone in Safari after deploy.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing.
