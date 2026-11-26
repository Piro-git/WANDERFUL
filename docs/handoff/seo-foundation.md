# Wanderful SEO foundation (days 1–3 of the 30-day plan)

- Branch `codex/seo-foundation`, started from `main` at 1f5e49a
- Goal: measure where visitors and sign-ups come from, make shared links show a preview, and lighten the homepages before content and distribution work starts

## Completed

- The homepages publish the nine route preview maps as separate files. Each homepage HTML file shrank from about 798 KB to 155 KB. The visible map loads lazily, and the others load when a visitor reaches for the route or activity switches.
- English and German share images (1200×630), `summary_large_image` cards, `og:locale` and `og:image` alt text on both homepages and both guides. The homepage structured data now includes an Organization with a 512 px logo.
- Vercel Web Analytics script on every page. A successful sign-up sends a `Signup` event with form, language and source, using the URL and referrer only, with nothing stored on the device. Brevo still receives exactly `EMAIL`, `email_address_check` and `locale`. `BREVO_SOURCE_FIELD` stays empty until a matching hidden attribute exists in Brevo.
- The privacy policy discloses Vercel Web Analytics and the sign-up event, and drops the stale font to-do note.
- IndexNow key file and `tools/indexnow.py` (dry run by default).
- `tools/check_site.py` now also checks share images, the `og:url` value, the Twitter card, the analytics script, the absence of embedded images on the homepages and a 400 KB homepage budget.

## Checks

- `python3 make_site.py site` followed by `python3 tools/check_site.py site` passed. A fresh build into an empty directory matched `site/` byte for byte.
- In Chrome at 390 px, with Brevo and analytics requests intercepted, both homepages loaded without errors or horizontal overflow. No route map loaded before the demo scrolled into view, exactly one loaded on scroll, and the rest loaded on hovering the switches. The Run switch showed its own map. A sign-up recorded `{form: hero, lang: en, source: reddit/social/launch}` with UTM parameters and `source: direct` on `/de`.

## Owner actions after merge

1. In Vercel, enable Web Analytics for `wanderful-site`. Confirm that `/_vercel/insights/script.js` returns 200.
2. Run `python3 tools/indexnow.py --submit` once the key file is live.
3. In Bing Webmaster Tools, import the site from Google Search Console.
4. In Search Console, request indexing for `/` and `/de`, which have new share metadata.
5. Optional: add a hidden `SIGNUP_SOURCE` attribute to the Brevo form, set `BREVO_SOURCE_FIELD`, and extend section 4 of the privacy policy.

## Next

Days 4–14: German versions of both guides, a "Can ChatGPT plan a hike?" article and an honest comparison page, each built around a real worked route.
