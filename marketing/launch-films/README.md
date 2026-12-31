# Wanderful launch films

Two short films for the launch, each in German and English, 60 fps, as 4K master and 1080p file. Every frame is code: `src/` is a web page whose `window.seek(t)` draws any moment, and `tools/render.mjs` captures it frame by frame.

| Film | Idea | Length |
| --- | --- | --- |
| `f1` "Elf Tabs" / "Eleven Tabs" | The pain (eleven tabs, no hike), then the app: say it, real routes on mapped trails, drag or say "shorter", rain check, go | 46.5 s |
| `f2` "Diese Stimme ist KI" / "This Voice Is AI" | Trust: what is AI, what is drawn, what is real; 24 checked chatbot hikes; AI understands, a routing service calculates; what we don't know; who gets your data | 49.2 s |

Both end with "Bald im App Store" / "Coming soon to iPhone". Do not swap this for "now" before the app is live.

## Rebuild

Needs macOS, Node 22, Google Chrome, ffmpeg and Python 3.12 (`numpy scipy librosa soundfile pyloudnorm`).

```sh
npm install --ignore-scripts
tools/make_frames.sh                                   # out/frames: the three AI clips as smooth single frames (slow)
node tools/render.mjs still out/st 1.2,17.9,30.5 --query "film=f1&lang=de"   # look at single moments
tools/sheet.sh out/st out/sheet.jpg                    # contact sheet
tools/all.sh f1.de f2.de f1.en f2.en                   # sound, picture, 4K and 1080p files, subtitles -> out/final
```

`WORKERS=2 PY=/path/to/python tools/all.sh …` uses two browsers and another Python. One browser draws about 5 frames a second on an 8 GB M2, so one film takes about ten minutes. The frames go to disk as JPEG pieces first (keep about 3 GB free). On the MacBook they come out at 3840×2160 even with `--scale 1`; `tools/finish.sh` keeps that as the 4K master and scales it down for 1080p. Run the same command again after an interruption and it continues with the finished pieces.

- `src/f1.js`, `src/f2.js`: the films. `src/app.js`: phone, app screens, map world, clip player. `src/end.js`: last card. `x('English', 'Deutsch')` picks the text.
- `src/timing/*.json`: written by `tools/make_timing.py`. Voice cuts, phrase and word times; picture, effects and subtitles follow them. In `f2` the waveform is the real loudness of the first sentence.
- `tools/make_kit.py`, `tools/make_map_assets.py`: take the drawn app parts and the Ilsenburg map from the planning design file (`docs/design/planning-ux/mockups.html` on `codex/planning-ux-build`).
- The app typeface (SF Rounded) is read from macOS while rendering and is not part of the repository.

## Where the facts come from

- Screens are redrawn as vectors from the new planning screens on `codex/planning-ux-build`. App wording comes from that branch (`Localizable.xcstrings`, `OnlinePlanningConsent.swift`, `ResearchPresentationViews.swift`). They are not screen recordings, and planning is shown at film speed. The "What to check" and consent screens are simplified.
- The three routes around Ilsenburg (14.5, 14.3 and 12.1 km) are the openrouteservice results of the design file. The packing and weather example is an example, not a forecast.
- "24 hikes, 6 missed the request" and "about 12 km requested, 19.4 km on the map": `wanderful-landing-trail-buddy/evidence/ai-route-check`, December 2026. The film says that it is a small sample and not a ranking, and does not name the assistants.
- Windows in the first scene of `f1` are invented and show no real service.
- Maps © OpenStreetMap contributors, routes © openrouteservice, terrain Austria DGM, EU-DEM, SRTM. No Apple Maps imagery.
- "Gemeinsame Ausflüge" / shared trips are left out because the feature is switched off.

## AI-generated parts

Voice (ElevenLabs "Dylan"), music (both films) and the three live-action clips of `f1` were made with Higgsfield. The clips carry the label "KI-Szene" / "AI scene", the end cards name voice, music and scenes. The people do not exist. `f2` has no AI pictures. All sound effects are synthesised in `tools/mix_audio.py`. Check the plan's commercial terms before using the films in paid ads.
