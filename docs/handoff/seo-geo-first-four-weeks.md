# Wanderful four-week search strategy

Branch `codex/seo-geo-first-four-weeks`. Strategy ready for review. Local writer. The editorial period is 30 November–27 December 2026.

## Completed

The [strategy](../research/seo-geo-first-four-weeks.md) records the first-party search baseline, 13 URL inspections and live canonical/language checks, competitor and practitioner research, a bilingual intent map, a four-week work order, a six-brief study design and a recurring scorecard. Positioning centers on showing how a concrete request becomes a reviewable route. The public site invites iPhone launch-list signups.

## Checks and limits

Read Google Web performance and the submitted sitemap, inspected every submitted URL, fetched the live pages, compared language alternates and canonical targets, and reviewed the source for waitlist attribution. Reviewed Markdown references and diff formatting. The initial audit used read-only access. Paid competitor flows, on-trail navigation and the AI-answer baseline are still untested. The English and German comparison guides now cite current provider documentation for trail discovery, custom routing and Mountain Maps GPS guidance. Titles, summaries and modification dates were updated. The landing site validator passed all 13 URLs, a fresh build matched the generated site byte for byte, and both guide links point to a waitlist section containing an email field in local and live HTML.

## Live launch-list check · 30 November 2026

Verified the live English comparison article and homepage against the corresponding HTML at the current main commit. From a fresh browser session, followed the article CTA to the footer form. The browser retained the guide path as its referrer. A single tagged QA address submitted successfully, the browser showed the check-inbox instruction, and the analytics event endpoint returned HTTP 200. The confirmation email arrived and its subscription link opened a Brevo-hosted success page. Count this subscription as QA when reviewing traction.

The site sends its analytics event on successful form submission. Its Brevo source field is unset, and the form does not transmit the guide path. Confirmation ended on the provider site. The supported conclusion is that the guide can lead to a confirmed subscription. Connecting an individual confirmation to the acquisition guide or to an organic search channel is still unverified. The test began directly on the guide. No subscriber address, private confirmation URL, analytics identity or device identifier is included here.

## Physical iPhone route recording · 30 November 2026

[Captioned screen recording](../research/media/schneverdingen-iphone-route.mp4) from a physical iPhone 17 Pro running Wanderful Local 1.0, build 1. The previously installed development build 19 would no longer launch. Built the app from the task checkout at `75292ee` (app source matching main at `1a45d4e`), verified signing, and installed the update over Wi-Fi using the same app identity. The owner verified the updated app opened.

The normal planning UI received one request for a 7–9 km loop starting and finishing at Schneverdingen railway station in Germany with under 150 m total ascent. It returned one 6.4 km loop with 58 m of ascent. Distance was 0.6 km below the requested range and 1.6 km below the 8 km midpoint shown by the app. The route map displayed a shared start/finish marker. Precise station entrance alignment was not independently measured. Tapping Start Route opened Route Guidance with a first maneuver and zero progress. This was a stationary demonstration.

The on-device UI run passed. Reviewed the request, suggestions, detail map and guidance capture. The 28-second H.264 edit accelerates planning footage eightfold, holds the results for readability and conceals the live GPS map. Verified the final file decodes and spot-checked all segments. Raw phone video and private test data are excluded from the repository.

## Loop-guide update · 30 November 2026

Both loop guides include the 28-second recording and a localized account of the request, result and 600 m shortfall. Each homepage links from its route preview to the example in its own language. The native player uses a small poster and loads the MP4 on playback.

Current main and the task branch both reproduced their generated sites and passed all 14 sitemap page checks. In Chrome at 390 px, both homepage links opened the correct section, the pages fit the viewport, and the 28.29-second video played in both languages. Chrome fetched no MP4 before playback. The published asset matches the reviewed recording byte for byte.

## Next work unit

Use the week-one checklist. Review the comparison and loop-guide updates in PR #70, decide whether guide-level attribution is needed on confirmed subscribers, recheck German indexing after recrawl, and collect the first fixed AI prompt sample. Read the current task branch and check for intervening site changes before implementation.

## Pre-publication measurement · 5 December 2026

Google AI Mode answered the first three fixed questions in each language in separate browser tabs with the default network location and English/German interfaces. None of the six displayed answers named Wanderful. For the app-discovery question, English led with komoot and TrailNav and linked trailnav.app and hiiker.app/trailgpt. German led with komoot and Outdooractive. For the loop question, English linked komoot.com/help/routeplanner and German discussed elevation profiles. For the ChatGPT question, English linked the AllTrails and komoot announcements and German linked ALPIN's coverage. These are observations of the answers, not independent verification of competitors' capabilities. Full citation sets were not captured.

Google challenged the first branded query. The remaining branded sample was not scored. ChatGPT Search showed “Unable to connect” on the first English prompt (HTTP 401). No ChatGPT responses were scored. Reuse the strategy's exact bilingual prompts at follow-up.

Merged current origin/main into the branch. Both trees reproduced the committed landing site and passed tools/check_site.py covering all 14 sitemap pages.
