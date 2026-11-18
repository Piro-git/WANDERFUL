# Wanderful landing page handoff

The German product preview lives in `wanderful-landing/` on `codex/wanderful-landing-page`, based on verified `main` at `c329d97bb4`. The static files run independently of the iOS app and backend. The host-specific configuration is maintained with the private Sites preview.

## What shipped

- Wanderful’s home-screen landscape, Trail Buddy, prompt card, and activity icons informed the hero. The route demo uses the app’s route-detail structure with a map, distance, time, and ascent.
- The loop and point-to-point examples use real OpenStreetMap geometry precomputed for the preview. The estimate note covers time and ascent. The route switcher works offline once the page is loaded.
- The trust section explains the role of AI, the mapped path network, and how users can prepare for current conditions.
- The main action opens the demo while the page is in review. A public release link is needed before changing that action into a download CTA.

## Verification

Checked the site in Codex’s browser at 320, 375, 775, 1009, and 1472 content pixels. Verified the demo anchor, mouse and keyboard route switches, route text and stats, map switching, visible selection, and asset loading. Checked JavaScript syntax, local links and inline symbols, SVG parsing, and the staged diff.

Compared the three design concepts against the 1487 × 1058 desktop browser viewport and full-page capture.

| Area | Verified result |
| --- | --- |
| Header and hero copy | Kept the logo, two nav labels, headline, calls to action, example prompt and activity strip. Smoothed a German sentence and used an arrow for the demo link. |
| Layout and palette | Kept the left-aligned headline, right-hand mint scene, cream canvas, yellow selection, and dark-green trust panel. |
| Type and imagery | Used the original mascot and app icons. Loosened headline letter spacing and fixed the clipped illustration and tablet wrap. |
| Route panel | Preserved the concept’s split layout, route controls and stat row. Replaced the illustrated map and example numbers with sourced routes. Increased the map height to show the whole loop. |
| Trust and footer | Kept the three icon rows and simple footer. Added concrete route, estimate, and pre-hike language. Used working section links in the footer. |

For local QA, start `python3 -m http.server 8742 --directory dist` from `wanderful-landing/`. See its README for source attribution.
