# German landing page copy

- Goal: make the German homepage (`/de`) read like native German startup copy focused on conversion, with the same pain points and dream outcome as the English page, instead of a literal translation.
- Changed: German strings in `wanderful-landing-trail-buddy/german.py` (hero, pains, dream outcome, value sections, trust section, FAQ, sign-up messages, interactive examples), the German meta description in `make_site.py`, and the regenerated `site/de.html`. The English page is unchanged.
- Fixed: tapping Trail Buddy on `/de` cycled back to the English greeting; the greeting is now in the script translations.
- Kept honest: no new claims beyond the English page; wishes stay wishes, coverage limits and safety checks are still stated.
- Checks: `python3 make_site.py site`, `python3 tools/check_site.py site`, `node --check` on the German script, `git diff --check`, scan for untranslated English text, and Chrome screenshots at 390 px and 1440 px.
- Next: owner reviews the wording; merging to main deploys getwanderful.app/de.
