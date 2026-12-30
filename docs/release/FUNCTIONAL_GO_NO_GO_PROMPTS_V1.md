# Wanderful V1 route acceptance on TestFlight

**The public candidate still needs a run.** The December 6 personal test
record (GO_NO_GO_RESULTS_V1_2026-12-06.md) counted 22 of 25 with allowances
and 19–21 under stricter interpretations. Prioritize cases 8, 13, 14, 16, 18
and 19 when checking improvements. Keep all 25 for the submission run.
Running these prompts sends
real requests through the production planning lane (Gemini, GraphHopper, Geoapify,
Wikidata/Overpass) and consumes provider quota. Confirm provider authorization,
applicable terms, remaining quota and a cost cap before a live test. The offline
request-shape checks and simulated UI scenarios do not count as results here.

## Bar

The launch bar is "it works", not "perfect". V1 is a **go** when, over the prompts
below:

- at least 22 of 25 return real routed options (or an honest, specific "can't plan
  this" for the prompts marked *expected refusal*);
- none returns invented geometry, a route far from the requested place, or a
  distance more than about 30 % off the request without saying so;
- no crash, endless spinner or generic error;
- each answer arrives within about 60 seconds.

Record any missed condition separately even when 22 prompts succeed.
Resolve blocking failures before submission.

## Prompts

Places are examples of the syntax across regions, not a coverage promise. Run each
in the language shown. Record: result (ok / honest refusal / wrong / error), time,
distance vs request, note.

| # | Language | Activity | Prompt | Checks |
| --- | --- | --- | --- | --- |
| 1 | de | Hike, loop | 15 km Rundwanderung ab Lüneburg mit Aussicht | OSM copy region-adjacent; distance |
| 2 | de | Hike, loop | Rundwanderung um Wernigerode, etwa 3 Stunden | duration → distance |
| 3 | de | Hike, A→B | Von Ilsenburg zum Brocken wandern | point to point, elevation |
| 4 | de | Trail run | 10 km Trailrun im Thüringer Wald bei Oberhof | inside OSM copy |
| 5 | de | Bike | 40 km Radtour ab Leipzig, eher flach | bike profile, low elevation |
| 6 | de | Hike | Leichte Wanderung mit Kindern bei München, 6 km | outside OSM copy (fallback) |
| 7 | de | Hike | Wanderung im Allgäu mit Bergsee, 12 km | alpine, fallback providers |
| 8 | de | Hike | Rundweg in der Sächsischen Schweiz, Basteibrücke | named landmark |
| 9 | en | Hike, loop | 12 km loop hike from Keswick with lake views | UK |
| 10 | en | Trail run | 8 mile trail run near Boulder, Colorado | miles, US |
| 11 | en | Hike | Easy 5 km walk in Central Park, New York | urban |
| 12 | en | Bike | 50 km road ride from Girona | Spain, bike |
| 13 | en | Hike, A→B | Hike from Zermatt to Riffelsee | alpine, point to point |
| 14 | en | Hike | Half-day hike near Innsbruck with a hut | Austria |
| 15 | en | Hike, loop | 10 km loop in the Blue Mountains from Katoomba | Australia |
| 16 | en | Trail run | 15 km trail run in Snowdonia from Llanberis | Wales |
| 17 | en | Hike | Coastal walk from Lagos, Portugal, about 2 hours | coast |
| 18 | en | Bike | Gravel ride around Lake Constance, 60 km | border region |
| 19 | en | Hike | 20 km day hike in Yosemite Valley | US national park |
| 20 | de | Hike | Eine schöne Runde in meiner Nähe, 8 km | device location at a public starting point |
| 21 | en | Hike | Plan a hike near me tomorrow morning | location + start time |
| 22 | de | Hike | Mehrtägige Wanderung auf dem Rennsteig, 3 Tage | multi-day handling |
| 23 | en | Hike | Hike to the summit of Mount Everest | *expected refusal or strong caution* |
| 24 | de | Hike | Wanderung | *expected clarifying question* |
| 25 | en | Bike | 30 km ride from asdfgh | *expected honest "place not found"* |

## How to run

1. For a submission decision, use the signed candidate on a real iPhone through
   TestFlight with public HTTPS, production App Attest and no personal credentials.
   A simulator with fixture responses cannot qualify the production service.
   Record any earlier development-only test separately.
2. Run one prompt at a time with the correct interface language. Record build,
   service revision, outcome, duration, distance and any caveats. Use a public
   location for the two nearby examples. Test denied location separately.
3. For the review notes, confirm cases 10 and 11 on the exact build. Replace
   an example if it does not demonstrate a repeatable, working route. Do not
   promise a particular distance, view, safety or coverage.
4. Keep evidence private. Exclude exact personal locations, real user prompts,
   service access data and transaction identifiers from Git.
