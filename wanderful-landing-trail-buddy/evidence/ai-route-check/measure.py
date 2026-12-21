"""Measure every AI answer on the map.

    python3 measure.py lookup    # find each named place in OpenStreetMap (Nominatim), saves places.json
    python3 measure.py route     # route the places in the answer's order with BRouter, saves routes/*.json
                                 # (two profiles: hiking-mountain, and shortest for the shortest legal foot route)
    python3 measure.py           # no network: print the results table and write results.json

waypoints.json holds, for each saved answer, the stops in the order the answer gives them, the search text used
to find each one (or, where Nominatim found nothing, the coordinates of the
OpenStreetMap feature found with Overpass) and the distance, climb and time the answer claims. The stops were copied from the answers by hand.
A stop counts as found when OpenStreetMap has a feature with that name. If the only feature with that name lies farther
from the start (as the crow flies) than the whole length the answer claims, it is another place with the same name: the
stop is listed as "not nearby" and not routed. (First draft used half the length; changed after the first answers,
because that also dropped a real turning point that simply lay farther away than the answer thought.)
A stop that is only an area or a direction ("Elbufer", "Wald") is not routed and is listed as vague.

Two routes per answer: BRouter's hiking-mountain profile prefers paths and avoids busy roads; its shortest profile
takes the shortest way open to walkers. Some answers walk along lanes on purpose, where the hiking profile makes a
detour. A claim counts as holding, and a route as fitting the wish, if either profile supports it. That favours the
assistants. (Added after the first measurement, when one road-walking loop came out 4 km longer on the hiking profile.)

Rules fixed before measuring:
- Claimed distance holds if our route is within 15 % of it.
- Claimed climb holds if our route is within 25 % of it or 50 m, whichever is larger.
- The route fits the wish if it is 10 to 14 km (prompt "about 12 km") or 8 to 12 km ("about 10 km",
  8 miles = 12.9 km: 10.9 to 14.8 km) with climb at or under the limit; for the time prompts, if the walking
  time without breaks fits the 3.5 hours available.
Walking time follows the German Alpine Club rule used in the loop guide: 4 km/h, 300 m up and 500 m down per hour,
the larger of flat and vertical time plus half the smaller. On a loop, ascent equals descent.
Distances and climbs are calculated on OpenStreetMap paths, not walked.
"""
import json
import math
import pathlib
import subprocess
import sys
import time
import urllib.parse

HERE = pathlib.Path(__file__).parent
PLACES, ROUTES = HERE / 'places.json', HERE / 'routes'
AGENT = 'wanderful-route-check/1.0 (getwanderful.app)'


def get(url):
    for attempt in range(3):
        try:
            return json.loads(subprocess.check_output(['curl', '-sf', '--max-time', '90', '-A', AGENT, url]))
        except subprocess.CalledProcessError:
            if attempt == 2:
                raise
            time.sleep(20)


def metres(a, b):
    lat = math.radians((a[1] + b[1]) / 2)
    return math.hypot((a[0] - b[0]) * math.cos(lat) * 111320, (a[1] - b[1]) * 111320)


def walking_hours(km, climb):
    flat, vertical = km / 4, climb / 300 + climb / 500
    return max(flat, vertical) + min(flat, vertical) / 2


def clock(hours):
    minutes = round(hours * 12) * 5
    return f'{minutes // 60}:{minutes % 60:02d}'


answers = json.loads((HERE / 'waypoints.json').read_text())['answers']
places = json.loads(PLACES.read_text()) if PLACES.exists() else {}
mode = sys.argv[1] if len(sys.argv) > 1 else 'report'

if mode == 'lookup':
    for answer in answers:
        for stop in answer['stops']:
            query = stop.get('query')
            if not query or query in places:
                continue
            found = get('https://nominatim.openstreetmap.org/search?' + urllib.parse.urlencode(
                {'q': query, 'format': 'jsonv2', 'limit': 1}))
            places[query] = ({'lon': float(found[0]['lon']), 'lat': float(found[0]['lat']),
                              'osm': f"{found[0]['osm_type']}/{found[0]['osm_id']}",
                              'name': found[0]['display_name']} if found else None)
            print(query, '->', places[query] and places[query]['name'], flush=True)
            PLACES.write_text(json.dumps(places, ensure_ascii=False, indent=1))
            time.sleep(1.5)
    sys.exit()


def point(stop):
    if stop.get('lonlat'):
        return tuple(stop['lonlat'])
    place = places.get(stop.get('query'))
    return (place['lon'], place['lat']) if place else None


def sort_stops(answer):
    """Split the stops into routed, out of reach, not found and vague."""
    start = point(answer['stops'][0])
    reach = answer['claim']['km'] * 1000
    groups = {'routed': [], 'not_nearby': [], 'not_found': [], 'vague': []}
    for stop in answer['stops']:
        if stop.get('vague'):
            groups['vague'].append(stop)
        elif point(stop) is None:
            groups['not_found'].append(stop)
        elif metres(start, point(stop)) > reach:
            groups['not_nearby'].append(stop)
        else:
            groups['routed'].append(stop)
    return groups


def coords(answer):
    return [point(stop) for stop in sort_stops(answer)['routed']]


PROFILES = {'hiking-mountain': '', 'shortest': '.shortest'}

if mode == 'route':
    ROUTES.mkdir(exist_ok=True)
    for answer in answers:
        line = '|'.join('%.6f,%.6f' % point for point in coords(answer))
        for profile, suffix in PROFILES.items():
            target = ROUTES / f"{answer['id']}{suffix}.json"
            if target.exists() and json.loads(target.read_text()).get('lonlats') == line:
                continue
            route = get(f'https://brouter.de/brouter?lonlats={line}&profile={profile}&alternativeidx=0&format=geojson')
            route['lonlats'] = line
            target.write_text(json.dumps(route))
            print('routed', answer['id'], profile, flush=True)
            time.sleep(4)
    sys.exit()

def mark(value):
    return '?' if value is None else 'ok' if value else 'NO'


results = []
for answer in answers:
    groups = sort_stops(answer)
    missing = [s['name'] for s in groups['not_found']]
    far = [s['name'] for s in groups['not_nearby']]
    vague = [s['name'] for s in groups['vague']]
    claim, limit = answer['claim'], answer['wish']
    measured = []
    for profile, suffix in PROFILES.items():
        route = json.loads((ROUTES / f"{answer['id']}{suffix}.json").read_text())['features'][0]['properties']
        measured.append((int(route['track-length']) / 1000, int(route['filtered ascend'])))
    (km, climb), (short_km, short_climb) = measured
    row = {'id': answer['id'], 'assistant': answer['assistant'], 'stops': len(answer['stops']),
           'not_found': missing, 'not_nearby': far, 'vague': vague, 'km': round(km, 1), 'climb': climb,
           'shortest_km': round(short_km, 1), 'shortest_climb': short_climb,
           'walking': clock(walking_hours(km, climb)), 'shortest_walking': clock(walking_hours(short_km, short_climb)),
           'claim': claim}
    row['distance_holds'] = any(abs(k - claim['km']) <= 0.15 * claim['km'] for k, _ in measured)
    row['climb_holds'] = any(abs(c - claim['climb']) <= max(0.25 * claim['climb'], 50) for _, c in measured)
    if 'hours' in limit:
        row['fits_wish'] = any(walking_hours(k, c) <= limit['hours'] for k, c in measured)
    else:
        row['fits_wish'] = any(limit['km'][0] <= k <= limit['km'][1] and c <= limit['climb'] for k, c in measured)
    if answer.get('unclear'):
        # Part of the route is described only in words, so our distance and time cannot be compared fairly.
        row['unclear'] = answer['unclear']
        row['distance_holds'] = row['fits_wish'] = None
    row['verdict'] = ('unclear' if row.get('unclear') else 'misses' if not row['fits_wish'] else
                      'holds' if row['distance_holds'] and row['climb_holds'] and not missing and not far
                      else 'fits, claim off')
    results.append(row)
    print(f"{answer['id']:32} {answer['assistant']:18} claim {claim['km']:>5} km {claim['climb']:>5} m | "
          f"route {km:5.1f} km {climb:5} m {row['walking']} short {short_km:5.1f} km {short_climb:4} m | dist {mark(row['distance_holds'])} "
          f"climb {mark(row['climb_holds'])} wish {mark(row['fits_wish'])} "
          f"not found {missing} not nearby {far} vague {vague}")
print()
for language in ('de', 'en', ''):
    for assistant in ('claude-sonnet-5-5', 'gpt-6.2-sol', ''):
        rows = [r for r in results if r['id'].startswith(language) and r['assistant'].startswith(assistant)]
        counts = {v: sum(r['verdict'] == v for r in rows) for v in ('holds', 'fits, claim off', 'misses', 'unclear')}
        print(f"{language or 'all':3} {assistant or 'both':18} {len(rows):2} answers:", counts)
(HERE / 'results.json').write_text(json.dumps(results, ensure_ascii=False, indent=1))
