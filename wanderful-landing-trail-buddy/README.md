# Wanderful landing page (Trail Buddy edition)

A single self-contained `index.html` in the current Wanderful design language: mint sky, valley green, ink outlines, sun-yellow actions and Trail Buddy as the guide. It has no build step and no runtime requests except Google Fonts (Nunito). Photos are embedded.

The file is a page body: the private Artifact preview wraps it in a document skeleton. To host it elsewhere, add `<!doctype html>`, `<html lang="en">`, a charset and a viewport meta around it.

## Sections

Value first, trust later: what you get comes before how it works.

1. Hero: "Your perfect day outside. Planned for you.", a "Coming soon to the App Store" badge with a notify-me email form, the home-screen scene and a "Where to today?" card.
2. Sound familiar?: three pains with other trail apps (endless lists, misleading difficulty, long drives to a trailhead) and the dream outcome.
3. Your route: personal routes instead of a list, in the same card style as the activities section. The large "Adventure starts at your door" card holds a phone showing the app's route screen as built in `RouteDetailView` (map hero with the drawn ridge, green valley, title, route type and activity pills, Distance, Time and Climb tiles, "The trail in profile" landscape, Day by day for multi-day trips, and the yellow Start Route button). Two switches change the route type (Loop, A to B, Multi-day) and the activity (Hike, Run, Ride), each showing a real route around the Zugspitze. On desktop the phone screen scrolls. Three small illustrated cards follow.
4. Along the way: the route-screen highlights timeline for the Seebensee hike below the Zugspitze, with three credited photos.
5. Hike it. Run it. Ride it.: hikes and walks first, plus trail runs and bike tours, each with its own illustrated icon.
6. Before you go: a packing checklist and four app features. The weather example and its MET Norway credit were removed because V1 ships with route weather off (it will use Apple WeatherKit once enabled).
7. Behind the scenes: the research card for Grindelwald, Yosemite or Zermatt.
8. Why you can trust it, FAQ, and a closing scene with a second App Store badge and form.

On phones (up to 720 px wide) a bar with “Get notified” sticks to the bottom of the screen once the hero form has scrolled away. It hides while a sign-up form or the footer is visible and after signing up. Tapping it jumps to the closing form and focuses the email field; a sign-up from there is counted with the form name `sticky`.

## Early access list

Both forms send the email address to the Brevo sign-up form (`BREVO_FORM` in the page script), the same request Brevo's own embed makes (`POST …?isAjax=1` with `EMAIL`, the `email_address_check` trap field and `locale`). Brevo adds the contact to the early access list only after the person confirms the double opt-in email. The page then says "Check your inbox and tap the link to confirm". If Brevo's confirmation redirect points to the page with `?confirmed=1`, the page shows "You're confirmed". The URL is public, not a secret. If Brevo can't be reached (offline, or inside the private claude.ai preview, which blocks requests to other sites), the page says so and links to the Brevo form instead of pretending to save.

Before collecting real emails: verify the sending domain in Brevo, set the confirmation redirect, and add an Impressum and a privacy policy that names Brevo as the email provider.

The badge is Wanderful's own design with the app icon, not Apple's badge: third parties may not use the Apple logo or make their own App Store badges. When the app is set up for pre-order in App Store Connect, replace it with Apple's official "Pre-order on the App Store" badge, and with "Download on the App Store" once it is live.

## Content notes

- The Seebensee route (top of the Ehrwalder Alm gondola, Seebensee, Coburger Hütte, Drachensee and back) is an example. Distance (12.6 km) and climb (about 620 m) were measured with BRouter on OpenStreetMap trails; the moving time is estimated at the app's pace. The packing list and research results are illustrated examples and labelled as such.
- The nine example routes in the phone (Eibsee, Seebensee, Gaistal, Reintal, Ehrwald to Garmisch, Around the Wetterstein and others) were routed with BRouter on OpenStreetMap data; distance and climb are the router's values, times are estimated (hike 4 km/h plus 1 h per 600 m, run 9 km/h plus 1 h per 700 m, ride 18 km/h plus 1 h per 600 m). The maps are drawn from OpenFreeMap vector tiles (OpenMapTiles schema, OpenStreetMap data) with terrain shading from Terrain Tiles on AWS, not Apple Maps, so no Apple Maps imagery is used in marketing. Credits for OSM, the terrain sources (Austria DGM, EU-DEM, SRTM) and BRouter are in the footer.
- `route-maps/` regenerates the maps and route data: `pip install -r requirements.txt`, then from that folder `python fetch_routes.py` (optional, re-routes via brouter.de), `python make_data.py` and `python inject.py` to write the data into `index.html`.
- Photos, via Wikimedia Commons, cropped: Seebensee by Christian Pulfrich (CC BY-SA 4.0), Coburger Hütte by Thomas Then (CC BY 3.0), Drachensee by Tiia Monto (CC BY-SA 3.0). Credits appear on each card and in the footer with links.

## Hosting (getwanderful.app)

Vercel project `wanderful-site` serves the generated `site/` directory from GitHub `main`. The folder contains the English and German homepages, the hiking guide, support and legal pages, the self-hosted Nunito fonts, and the sitemap.

From this directory, regenerate the hosted site and check the pages before release.

```sh
python3 make_site.py site
python3 tools/check_site.py site
```

The build uses the checked-in font files and route demo data. It publishes the nine embedded route maps as `images/routes/*.jpg`, so the homepage downloads only the visible map and fetches the others when a visitor reaches for the route or activity switches.

### Share images, analytics and IndexNow

- `social/og-en.jpg`, `social/og-de.jpg` (1200×630) and `social/logo-512.png` are checked in. After changing `social/card.html` or the copy in `tools/make_social.py`, run `python3 tools/make_social.py` on a Mac with Chrome installed.
- Every page loads Vercel Web Analytics from `/_vercel/insights/script.js`. It records data only after Web Analytics is enabled for the `wanderful-site` project in Vercel. A successful sign-up sends a `Signup` event with the form, language and visit source (UTM parameters or referrer host). Custom events may require a paid Vercel plan; page views and UTM breakdowns work without them.
- To store the visit source with each Brevo contact, add a hidden text attribute to the Brevo form, then set its name in `BREVO_SOURCE_FIELD` in `index.html`. Update section 4 of the privacy policy at the same time.
- Guides are listed in `GUIDES` in `make_site.py` with the date each went live and the date its content last changed. Change the second date only for content edits, not link or layout changes; it feeds the Article structured data and the sitemap `lastmod`. Hub pages (`/guides`, `/ratgeber`), breadcrumbs and `llms.txt` are generated from the same list, so a new guide needs only a new entry there and in `check_site.py`'s `guide_pairs`.
- `404.html` is the not-found page Vercel serves for unknown paths. It is `noindex` and stays out of the sitemap.
- After a release, run `python3 tools/indexnow.py --submit` to notify Bing and other IndexNow engines. Without `--submit`, it only lists the URLs.

## Search Console brief

On a Mac with the read-only `google_search_console` MCP configured in Codex, run the brief with the MCP server's Python interpreter.

```sh
seo_mcp_python=$(codex mcp get google_search_console --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["transport"]["command"])')
"$seo_mcp_python" tools/seo_brief.py
"$seo_mcp_python" tools/seo_brief.py --country DEU
```

The brief reports the sitemap state and the most visible landing pages and non-brand queries among Google's finalized results for the last 28 days of available reporting. Use it to choose the next article topic once relevant queries appear. Review each draft against mapped route evidence and current local sources before publication.
