"""Recalculate the four same-start routes compared in the loop-hike guides.

    python3 compare_loops.py            # routes via brouter.de, prints the table
    python3 compare_loops.py --times    # prints the guides' walking-time table (no network)

"Repeated" is the share of the line that runs over a map segment already used earlier on the route.
Walking time follows the German Alpine Club rule: 4 km/h, 300 m up and 500 m down per hour,
then the larger of the flat and vertical times plus half the smaller one. Breaks are extra.
"""
import json
import math
import subprocess
import sys
import time

POINTS = {'start': (10.98995, 47.45674), 'north': (10.972328, 47.462926), 'west': (10.960262, 47.458745),
          'south': (10.971566, 47.450684), 'south-east': (10.983658, 47.455056),
          'badersee': (11.01635, 47.47336), 'grainau': (11.02595, 47.47532), 'hammersbach': (11.04561, 47.46525)}
ROUTES = {'Around the lake': ['start', 'north', 'west', 'south', 'south-east', 'start'],
          'Via Badersee': ['start', 'badersee', 'start'],
          'Via Grainau': ['start', 'badersee', 'grainau', 'start'],
          'Via Hammersbach': ['start', 'badersee', 'grainau', 'hammersbach', 'start']}


def walking_hours(km, climb):
    flat, vertical = km / 4, climb / 300 + climb / 500
    return max(flat, vertical) + min(flat, vertical) / 2


def clock(hours):
    minutes = round(hours * 12) * 5
    return f'{minutes // 60}:{minutes % 60:02d}'


def metres(a, b):
    return math.hypot((a[0] - b[0]) * math.cos(math.radians(47.46)) * 111320, (a[1] - b[1]) * 111320)


if '--times' in sys.argv:
    climbs = (100, 300, 600)
    print('km', *climbs, sep='\t')
    for km in (6, 8, 10, 12, 15):
        print(km, *(clock(walking_hours(km, climb)) for climb in climbs), sep='\t')
    sys.exit()
for name, stops in ROUTES.items():
    line = '|'.join('%s,%s' % POINTS[stop] for stop in stops)
    url = f'https://brouter.de/brouter?lonlats={line}&profile=hiking-mountain&alternativeidx=0&format=geojson'
    route = json.loads(subprocess.check_output(['curl', '-sf', '--max-time', '90', url]))['features'][0]
    seen, repeated, total = set(), 0, 0
    track = route['geometry']['coordinates']
    for a, b in zip(track, track[1:]):
        segment, length = frozenset([tuple(a[:2]), tuple(b[:2])]), metres(a, b)
        repeated += length if segment in seen else 0
        total += length
        seen.add(segment)
    km, climb = int(route['properties']['track-length']) / 1000, int(route['properties']['filtered ascend'])
    print(f'{name}: {km:.1f} km, {climb} m climb, {repeated / total:.0%} repeated, {clock(walking_hours(km, climb))} h')
    time.sleep(1)
