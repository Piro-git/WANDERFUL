# Task handoff

- Task / branch: launch video / `codex/launch-video`
- Status: ready for review
- Last writer: local; handed off
- Goal: a 77-second English launch film in Wanderful's look that shows the app, explains why it is good and builds trust

## Completed and decisions

- The film is code in `marketing/launch-video/`. Its README covers scenes, rebuild steps, fact sources and sound.
- Story: Friday night, a free Saturday, a chatbot hike that is 3.4 km longer than promised, 24 checked answers, then Wanderful from spoken request to Route Guidance, ending on "Honest beats perfect".
- Two end cards, because the app is not released yet: "Coming soon to iPhone" and "Now on iPhone".
- App screens are vector redraws in English. Maps are OpenStreetMap-based, not Apple Maps.
- Not shown, because not in V1 or switched off: route weather, offline maps.
- Rendered MP4s, captions and the audio mix are in the git-ignored `marketing/launch-video/out/`. The source rebuilds them.

## Checks

See the pull request for the final render checks.
No app, backend or website code is touched, so no iOS, backend or landing-page checks were run.

## Remaining and next action

- Owner: watch the film and choose where to publish it. Publish the "Now on iPhone" version only once the app is live.
- Owner: check the commercial terms of the AI voice and music before paid ads.
- Optional: German version, 9:16 cut.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
