# Hiking routing Phase 41 — first test on an iPhone

Branch `codex/hiking-routing-phase41`, stacked on Phase 40 (PR #142). Not merged, nothing deployed.

## Setup

The Mac serves the personal test lane with local map tiles, openrouteservice and Gemini. The phone reaches it through a temporary Cloudflare Quick Tunnel, 40 minutes per run (`backend/scripts/run-owner-phone-tunnel.py`). The owner approved the tunnel and the local test app `com.piroscheibe.wanderful.local`. Keys stay in the macOS keychain. Token, address and map tiles stay out of Git. The address is part of the app, so each new tunnel needs a build and an install.

## Found on the phone (25 December 2026)

"Ich möchte mit ein paar Freunden im Harz wandern gehen, 3 Tage von Ilsenburg nach Thale" gave no route. Gemini read it correctly: three days and no length. The app then took the comfortable outing from the hiking profile as the length of the whole trip. The planner aimed at 12.5 km, measured a route of 39.9 km and rejected all five attempts.

`retainExplicitEndpointTargets` drops such targets when start and end are fixed, but only covered day routes. It now covers trips over several days too. A length the user asked for still counts, and loops keep their default. `main` has the same error.

After the fix the server planned the same trip in 18.5 s: 63.3 km, 1,894 m up, over Ilsefälle, Brocken, Königshütter Wasserfall, Baumannshöhle, Rosstrappe and Hexentanzplatz, with Schierke and Wendefurth for the nights. Sent from the Mac in the app's format, not from the phone.

## Checks

- Four unit test classes in the simulator, 152 tests, no failure, no request to the server. New test: `testProfileOutingNeverSizesAMultiDayTrip`.
- Debug build for the iPhone, installed and started.
- Backend unchanged since Phase 40, so its tests were not run again.
- Not run: the full iOS unit and UI suites and a Release build.

## Watch out

**Never run the unit tests with `Configuration/PersonalTest.xcconfig` in place.** The test host then uses the phone lane. A first run caused about 20 real plans before it was stopped (80 Gemini calls in that session, at most about USD 0.83 with a paid key; 70 openrouteservice and 109 Geoapify requests). Move the file away for tests.

## Open

- The owner's judgement of the routes and stages on the phone.
- Web research was unavailable in the test lane (`interactive_web_research_disabled`).
- Rides do not work in this lane, there is no GraphHopper key.
- The local tiles are from 20 December 2026 and expire after seven days.
