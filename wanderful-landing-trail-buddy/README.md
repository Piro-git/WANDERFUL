# Wanderful landing page (Trail Buddy edition)

A single self-contained `index.html` in the current Wanderful design language: mint sky, valley green, ink outlines, sun-yellow actions and Trail Buddy as the guide. It has no build step and no runtime requests except Google Fonts (Nunito).

The file is a page body: the private Artifact preview wraps it in a document skeleton. To host it elsewhere, add `<!doctype html>`, `<html lang="en">`, a charset and a viewport meta around it.

## Sections

Version 3 follows a calm, Apple-style rhythm: one idea per section, centred headlines, lots of space and one interaction where it matters.

1. Hero: "Your perfect day outside. Planned for you.", an early access email form, the home-screen scene, Trail Buddy and a "Where to today?" card with example prompts.
2. Sound familiar?: three common planning pains and the dream outcome in one line.
3. Along the way: the route-screen highlights timeline with credited photos and the real stats of the Stubai Alps loop.
4. Research mode (main focus): one research card for Grindelwald, Yosemite or Zermatt. It shows wishes, places found and an honest note.
5. Hike it. Run it. Ride it.: hikes and walks as the main focus, plus trail runs and bike tours, each with its own illustrated icon and an example request.
6. Before you go: weather along the route, a daylight note, a packing checklist and four app features.
7. Why you can trust it: "AI researches. The map decides." with three promises, the open data sources and the planning-aid disclaimer.
8. FAQ, and a closing scene with a second early access form.

The pains were informed by outdoor-participation surveys (not knowing where to go, doubts about fitness and skill) and reporting on hikers misled by app difficulty ratings and time estimates.

## Early access list

Both forms use the same code. In the private claude.ai preview, a sign-up is saved in the Artifact's own database (collection `waitlist`, one entry per signed-in viewer, readable only by editors). On a hosted copy, set `WAITLIST_ENDPOINT` in the page script to a URL that accepts `POST {email, source}` as JSON, for example your newsletter tool or a small backend function. Without either, the form shows a "try again" error instead of pretending to save.

Before collecting real emails: add a privacy policy link and, for EU visitors, a double opt-in confirmation email.

## Content notes

- Research results, the forecast and the packing list are illustrated examples and are labelled as such on the page. The Stubai Alps stops, 12.9 km length and the photos come from a real route in the app.
- The two photos are cropped from the app's Along the way screen: Pilote2022, CC0, via Wikimedia Commons.
- The closing call to action says "Coming soon to iPhone". Replace it with the App Store link once the app is live.
