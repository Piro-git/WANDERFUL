"""Measure every answer of the prompt test on the map.

    python3 measure.py lookup    # find each named place and each wished start in OpenStreetMap (Nominatim), saves places.json
    python3 measure.py route     # route the stops in the answer's order with BRouter, saves routes/*.json
                                 # (two profiles: hiking-mountain, and shortest for the shortest legal foot route)
    python3 measure.py           # no network: print the table and write results.json

The rules are fixed in prompts.json ("rules"), before the first run. Tolerances and the walking-time rule are the
ones of ../ai-route-check/measure.py: distance within 15 %, climb within 25 % or 50 m; walking time by the German
Alpine Club rule (4 km/h, 300 m up and 500 m down per hour, larger part plus half the smaller).
A stop marked 'approx' has no OSM feature with exactly its name; it is placed at the feature named in waypoints.json
(a path or hamlet of the same name) and listed in results.json.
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
PROFILES = {'hiking-mountain': '', 'shortest': '.shortest'}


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


wishes = json.loads((HERE / 'prompts.json').read_text())['wishes']
answers = json.loads((HERE / 'waypoints.json').read_text())['answers']
places = json.loads(PLACES.read_text()) if PLACES.exists() else {}
mode = sys.argv[1] if len(sys.argv) > 1 else 'report'

if mode == 'lookup':
    queries = [w['start'] for w in wishes.values()] + [s.get('query') for a in answers for s in a['stops']]
    for query in queries:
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
    groups = {'routed': [], 'not_nearby': [], 'not_found': [], 'vague': []}
    if not answer['stops']:
        return groups
    start = point(answer['stops'][0])
    reach = (answer['claim']['km'] or 15) * 1000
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


if mode == 'route':
    ROUTES.mkdir(exist_ok=True)
    for answer in answers:
        line = '|'.join('%.6f,%.6f' % point(s) for s in sort_stops(answer)['routed'])
        if not line:
            continue
        for profile, suffix in PROFILES.items():
            target = ROUTES / f"{answer['id']}{suffix}.json"
            if target.exists() and json.loads(target.read_text()).get('lonlats') == line:
                continue
            route = get(f'https://brouter.de/brouter?lonlats={line}&profile={profile}&alternativeidx=0&format=geojson')
            route['lonlats'] = line
            target.write_text(json.dumps(route))
            print('routed', answer['id'], profile, flush=True)
            time.sleep(5)
    sys.exit()


def mark(value):
    return '?' if value is None else 'ok' if value else 'NO'


results = []
for answer in answers:
    wish = wishes[answer['wish']]
    groups = sort_stops(answer)
    claim = answer['claim']
    row = {'id': answer['id'], 'assistant': answer['assistant'], 'wish': answer['wish'],
           'prompt': answer['id'].split('.')[0].rsplit('-', 1)[1], 'claim': claim, 'stops': len(answer['stops']),
           'not_found': [s['name'] for s in groups['not_found']], 'not_nearby': [s['name'] for s in groups['not_nearby']],
           'vague': [s['name'] for s in groups['vague']],
           'approx': [s['name'] for s in groups['routed'] if s.get('approx')]}
    if answer.get('no_route') or not answer['stops']:
        reason = answer.get('no_route') or answer['unclear']
        row.update(verdict='no route to check' if answer.get('no_route') else 'unclear', reason=reason)
        results.append(row)
        print(f"{answer['id']:34} {row['verdict']}: {reason}")
        continue
    measured = []
    for suffix in PROFILES.values():
        props = json.loads((ROUTES / f"{answer['id']}{suffix}.json").read_text())['features'][0]['properties']
        measured.append((int(props['track-length']) / 1000, int(props['filtered ascend'])))
    (km, climb), (short_km, short_climb) = measured
    station = point({'query': wish['start']})
    routed = [point(s) for s in groups['routed']]
    row.update(km=round(km, 1), climb=climb, shortest_km=round(short_km, 1), shortest_climb=short_climb,
               walking=clock(walking_hours(km, climb)), shortest_walking=clock(walking_hours(short_km, short_climb)),
               start_from_station_m=round(metres(station, routed[0])), end_from_station_m=round(metres(station, routed[-1])))
    row['distance_holds'] = None if claim['km'] is None else any(abs(k - claim['km']) <= 0.15 * claim['km'] for k, _ in measured)
    row['climb_holds'] = None if claim['climb'] is None else any(
        abs(c - claim['climb']) <= max(0.25 * claim['climb'], 50) for _, c in measured)
    at_station = row['start_from_station_m'] <= 1000 and row['end_from_station_m'] <= 1000
    if 'hours' in wish:
        fits = any(walking_hours(k, c) <= wish['hours'] for k, c in measured)
    else:
        fits = any(wish['km'][0] <= k <= wish['km'][1] and c <= wish['climb'] for k, c in measured)
    row['starts_at_station'], row['fits_wish'] = at_station, at_station and fits
    if answer.get('unclear'):
        row['unclear'] = answer['unclear']
        row['distance_holds'] = row['fits_wish'] = None
    checkable = (row['distance_holds'] is not None and row['climb_holds'] is not None
                 and not row['not_found'] and not row['not_nearby'])
    row['verdict'] = ('unclear' if row.get('unclear') else 'misses' if not row['fits_wish'] else
                      'holds' if checkable and row['distance_holds'] and row['climb_holds'] else 'fits, claim off or missing')
    results.append(row)
    print(f"{answer['id']:34} claim {claim['km']} km {claim['climb']} m | route {km:5.1f} km {climb:4} m {row['walking']} "
          f"short {short_km:5.1f} km {short_climb:4} m {row['shortest_walking']} | start {row['start_from_station_m']} m "
          f"dist {mark(row['distance_holds'])} climb {mark(row['climb_holds'])} wish {mark(row['fits_wish'])} "
          f"not found {row['not_found']} far {row['not_nearby']} vague {row['vague']} -> {row['verdict']}")
print()
for prompt in ('loose', 'precise'):
    rows = [r for r in results if r['prompt'] == prompt]
    counts = {}
    for r in rows:
        counts[r['verdict']] = counts.get(r['verdict'], 0) + 1
    print(f'{prompt:8} {len(rows):2} answers:', counts)
(HERE / 'results.json').write_text(json.dumps(results, ensure_ascii=False, indent=1))
