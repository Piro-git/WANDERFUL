# Task handoff

- Task / branch: launch video / `codex/launch-video`
- Status: ready for review
- Last writer: local; handed off
- Goal: a 77-second launch film in English and German that shows the app, explains why it is good and builds trust, in Wanderful's look

## Completed and decisions

- The film is code in `marketing/launch-video/`. Its README covers scenes, rebuild steps, fact sources and sound.
- Story: Friday night, a free Saturday, a chatbot hike that is 3.4 km longer than promised, 24 checked answers, then Wanderful from spoken request to Route Guidance, ending on "Honest beats perfect".
- Two end cards, because the app is not released yet: "Coming soon to iPhone" and "Now on iPhone".
- German film for the owner's pitch: same length, music and beats, own voice take, German app wording, the Bad Schandau test case (12 km promised, 19.4 km real) and the end card "Bald im App Store". English output is unchanged.
- The mascot is the second-generation Trail Buddy from `docs/design/mascot` (PR #151), owner decision of 2026-12-31. `buddy()` in `src/lib.js` is the poseable version of that drawing; the app icon on the end card is `docs/design/app-icon/app-icon.svg` from the same PR.
- App screens are vector redraws of the app before the planning redesign (PR #151). Redraw them before the film is published with that app version. Maps are OpenStreetMap-based, not Apple Maps.
- Not shown, because not in V1 or switched off: route weather, offline maps.
- Rendered MP4s, captions and the audio mix are in the git-ignored `marketing/launch-video/out/`. The source rebuilds them.

## Checks

- German film, 4K and 1080p, rendered again on 2 January 2027 with the new Buddy and app icon: H.264, 60 fps, 77.6 s, with sound. Loudness −14.5 LUFS, peak −1.2 dBFS. No black stretches, three holds of about 0.9 s. Contact sheet and end card checked; sound and captions are unchanged.
- German voice transcribed from the finished mix with Whisper: every line recognised, word starts within 0.15 s of the on-screen words. "Wanderful" and "Eibsee" were heard as similar-sounding words.
- German film reviewed as contact sheets (36 frames per third) and as single stills for text fit.
- Review findings fixed: English "Hike it." and "So we built" waited for the wrong word, the guidance panel's progress now follows the marker, trailing spaces removed.
- English films rendered again after these fixes: H.264, 60 fps, 77.6 s, −14.5 LUFS, peak −1.0 dBFS, no black stretches, three holds of about 0.6 s. Contact sheet and both end cards checked.
- `tools/render.mjs` now ends Chrome itself after 10 s: one render had hung on closing it, after all frames were done.
- `stagingPhase1V2DiffCheckEvidence.test.js` fails on this branch and on main for the same three landing-page evidence files; this branch adds no finding.
No app, backend or website code is touched, so no iOS, backend or landing-page checks were run.

## Remaining and next action

- Owner: watch the film and choose where to publish it. Publish the "Now on iPhone" version only once the app is live.
- Owner: check the commercial terms of the AI voice and music before paid ads.
- Owner: listen to the German AI voice once; accent quality was not judged by a native speaker.
- Optional: German version without voice for talking over it, 9:16 cut.

## Continuation

Fetch this task branch, preserve existing work, inspect its commit and read this
file before editing. Main may not include this unfinished task yet.
