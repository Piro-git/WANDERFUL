# Wanderful launch video

77 seconds, 3840×2160 with a 1080p copy, 60 fps, in English and German. Every frame is code: `src/` is a web page whose `window.seek(t)` draws any moment of the film, and `tools/render.mjs` captures it frame by frame.

| Time | Scene | File |
| --- | --- | --- |
| 0:00 | Friday night, a free Saturday, a wall of trails for somebody else | `src/s1.js` |
| 0:09 | A chatbot's hike on a real map, then 24 checked answers | `src/s2.js` |
| 0:23 | "So we built Wanderful", spoken request, planning | `src/s3.js`, `src/phone.js` |
| 0:38 | 3D terrain, routing on mapped paths, request against result | `src/s5.js`, `src/terrain.js` |
| 0:49 | Profile, activities, multi-day tour, Route Guidance | `src/s7.js`, `src/s8.js` |
| 1:00 | "Honest beats perfect" and the end card | `src/s10.js` |

## Rebuild

Needs Node 22, Google Chrome, ffmpeg and Python 3.12 (`numpy scipy librosa soundfile pyloudnorm`).

```sh
npm ci --ignore-scripts
node tools/render.mjs still out/stills 26.2,42.7,63.4        # look at single moments
python tools/mix_audio.py                                    # out/mix.wav
node tools/render.mjs video out/soon.mp4 --scale 2           # all frames, about 12 minutes on an M2
node tools/render.mjs video out/launch-tail.mp4 --scale 2 --from 72 --query end=launch
tools/finish.sh                                              # 4K and 1080p MP4s and the captions
```

German film (same pictures, music and beats; German voice, text, app wording and evidence example):

```sh
node tools/render.mjs still out/stills 26.2,42.7,63.4 --query lang=de
python tools/mix_audio.py de                                 # out/mix.de.wav
node tools/render.mjs video out/de.mp4 --scale 2 --query lang=de
tools/finish.sh de
```

The scenes are laid out at 1920×1080. `--scale 2` draws the 3D terrain at 4K as well; without it Chrome on a Retina Mac still captures 4K frames, but the terrain is soft.

`src/timing.json` holds the narration cuts and word times. Picture, sound effects and music follow it. `src/timing.de.json` does the same for German; its `cues` map the English cue words the scenes wait for to the matching German moments. Both languages share the scene code: `x('English', 'Deutsch')` picks the text.

## End cards

- `wanderful-launch-coming-soon-4k.mp4` / `-1080p.mp4`: "Coming soon to iPhone". Usable before release.
- `wanderful-launch-now-on-iphone-4k.mp4` / `-1080p.mp4`: "Now on iPhone". Publish only once the app is live in the App Store.
- `wanderful-launch-deutsch-4k.mp4` / `-1080p.mp4`: "Bald im App Store". The scene code also has "Jetzt im App Store" (`--query "lang=de&end=launch"`), not rendered.

## Where the facts come from

- Routes, distances, climbs, times and hut-tour stages: the example routes of the landing page (`wanderful-landing-trail-buddy/route-maps`).
- "24 AI hikes, 6 missed the request": `wanderful-landing-trail-buddy/evidence/ai-route-check`, December 2026. The film says on screen that it is a small sample and not a ranking. The Edale prompt and answer are shortened from the same evidence. The German film shows its Bad Schandau case instead: promised about 12 km and 300–350 m of ascent, 19.4 km and 610 m on mapped paths (`tools/make_german_assets.py`).
- German app wording comes from `TrailMind/Localizable.xcstrings`, the tagline and "Bald im App Store" from the German website.
- App screens are redrawn as vectors from the SwiftUI screens and app copy. They are not screen recordings. The spoken request and its result are shown at film speed.
- Maps: © OpenStreetMap contributors. Terrain: Austria DGM, EU-DEM, SRTM. The maps come from `tools/make_map_assets.py` and `tools/make_detail_assets.py`. No Apple Maps imagery is used.
- Trail cards at 0:06 are invented, generic placeholders.

## Sound

Narration, the spoken request and the music are AI-generated (ElevenLabs models through Higgsfield). The effects are synthesised in `tools/mix_audio.py`. Check the plan's commercial terms before using the film in paid ads.
