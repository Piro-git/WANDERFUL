# Current App Review notes draft — 2026-09-10

Not submission-ready until placeholders and physical acceptance are complete. No upload or submission authorized in this round.

Wanderful is an iPhone outdoor planner. It uses backend AI-assisted planning and research to interpret a request and propose route context. Google Gemini participates in that processing; GraphHopper calculates route geometry and statistics. Do not describe the full request as remaining on-device.

## Reviewer path

1. On first launch, complete optional personalization or choose **Skip personalization**.
2. In Home, type a request with a concrete start place, activity and target distance, or tap **From here**, **Another place** or an idea and tap the words of the sentence.
3. Read the online data-sharing explanation. Online planning is off by default. Allow it in onboarding or Profile, or choose **Allow & plan route** when you first send a route request. Permission lasts for later requests, including follow-up answers and retries. Turn it off in Profile or from the online planning status in the composer. After turning it off, a request, follow-up answer or retry asks for permission before sending again. You can close without sending.
4. Plan the route, answer any clarification, compare the options on one map, pull up the panel for photos and notes, and open a route with **Take it**. **Adjust** changes the route.
5. Save a verified result, open Trips, export GPX using the system share sheet, and exercise local deletion.
6. In Profile, inspect Help & safety, Privacy & data, and the approved public links.

Reviewer prompt: PHONE TO INSERT the exact request that produced a real result in the final signed build, with date and build receipt. Example syntax is “Plan a 10 km hiking loop around [specific place]”; do not submit the bracketed placeholder.

No account is required in the current native flow. No reviewer credentials or secrets belong in this document. Backend availability and genuine AI must be checked separately from app launch. A local parser result or fixture is not proof of AI.

## Guidance and connectivity

Phone must append the accepted navigation behavior from navigation's handoff, including screen-lock/app-switch test results. Do not claim downloadable offline Apple maps. Local route data and instructions are distinct from map availability; AI planning and rerouting require connectivity. No emergency monitoring or safety guarantee.

## Purchases

Existing native StoreKit foundation includes product loading, Apple prices/periods, restore, management and transaction states. Current launch configuration disables monetization. Do not claim an active purchase path, free forever, a trial or particular prices. Enabling purchases requires actual product identifiers, benefits, price decision, legal links and sandbox verification.

## Submission completion fields

Final bundle ID/version/build, production backend operational receipt, real review contact, published legal URLs, final App Privacy answers, device screenshot receipt and tested reviewer request remain owner/phone inputs. Owner-only debug auto-acceptance is excluded from reviewer and consent proof.
