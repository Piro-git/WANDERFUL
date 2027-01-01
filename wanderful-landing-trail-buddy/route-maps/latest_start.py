"""Latest start times before sunset for the loops in the two loop-hike guides.

    python3 latest_start.py            # from the saved routes: table and latest_start.csv
    python3 latest_start.py --fetch    # re-route the six loops via brouter.de first

latest start = sunset - walking time - breaks - reserve, rounded down to 5 minutes.
Walking time is the rule in compare_loops.py (Alpine Club values, applied once to the loop).
Breaks are 15 minutes per two hours of walking, pro rata. The reserve is one hour.
Sunset follows the NOAA solar calculator equations for the loop's start point.
Times are CET (German starts) and GMT (British starts): no date here falls in summer time.
"""
import csv
import datetime as dt
import json
import math
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
DATA = HERE.parent / 'evidence' / 'loop-start-times'
RESERVE_MINUTES = 60

# name: (UTC offset in winter, via points as (lon, lat), first is start and finish)
LOOPS = {
    'Buckow': (1, [(14.0752, 52.5668), (14.07163, 52.58137), (14.05473, 52.57703), (14.0495, 52.5665), (14.06102, 52.55799)]),
    'Monschau': (1, [(6.2405, 50.5545), (6.228672, 50.562909), (6.21625, 50.5526), (6.239, 50.539), (6.2565, 50.542)]),
    'Titisee': (1, [(8.1575, 47.9030), (8.15471, 47.89441), (8.1400, 47.8880), (8.1270, 47.8935), (8.1450, 47.9010)]),
    'Edale': (0, [(-1.8163, 53.3650), (-1.8095, 53.3492), (-1.7965, 53.3540), (-1.78554, 53.36007)]),
    'Keswick': (0, [(-3.1347, 54.6013), (-3.1330, 54.5880), (-3.1235, 54.5780), (-3.10407, 54.59474), (-3.1000, 54.6025)]),
    'Pitlochry': (0, [(-3.73826, 56.70366), (-3.7500, 56.7050), (-3.76713, 56.72005), (-3.7750, 56.7420), (-3.75663, 56.72451)]),
}
DATES = [dt.date(2026, 11, 1), dt.date(2026, 11, 15), dt.date(2026, 12, 1), dt.date(2026, 12, 15),
         dt.date(2027, 1, 1), dt.date(2027, 1, 15), dt.date(2027, 2, 1), dt.date(2027, 2, 15),
         dt.date(2027, 3, 1), dt.date(2027, 3, 15)]


def walking_hours(km, climb):
    flat, vertical = km / 4, climb / 300 + climb / 500
    return max(flat, vertical) + min(flat, vertical) / 2


def walking_minutes(km, climb):
    return round(walking_hours(km, climb) * 12) * 5


def sunset(date, lon, lat, offset):
    """Local sunset in minutes after midnight (NOAA solar calculator, zenith 90.833 degrees)."""
    minutes = 16 * 60
    for _ in range(2):  # second pass evaluates the sun's position at the sunset just found
        days = (date - dt.date(2000, 1, 1)).days - 0.5 + (minutes / 60 - offset) / 24
        t = days / 36525
        mean_long = (280.46646 + t * (36000.76983 + 0.0003032 * t)) % 360
        anomaly = math.radians(357.52911 + t * (35999.05029 - 0.0001537 * t))
        eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        centre = (math.sin(anomaly) * (1.914602 - t * (0.004817 + 0.000014 * t))
                  + math.sin(2 * anomaly) * (0.019993 - 0.000101 * t) + math.sin(3 * anomaly) * 0.000289)
        node = math.radians(125.04 - 1934.136 * t)
        apparent = math.radians(mean_long + centre - 0.00569 - 0.00478 * math.sin(node))
        obliquity = math.radians(23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
                                 + 0.00256 * math.cos(node))
        declination = math.asin(math.sin(obliquity) * math.sin(apparent))
        y = math.tan(obliquity / 2) ** 2
        l = math.radians(mean_long)
        equation = 4 * math.degrees(y * math.sin(2 * l) - 2 * eccentricity * math.sin(anomaly)
                                    + 4 * eccentricity * y * math.sin(anomaly) * math.cos(2 * l)
                                    - 0.5 * y * y * math.sin(4 * l) - 1.25 * eccentricity ** 2 * math.sin(2 * anomaly))
        phi = math.radians(lat)
        hour_angle = math.degrees(math.acos(math.cos(math.radians(90.833)) / (math.cos(phi) * math.cos(declination))
                                            - math.tan(phi) * math.tan(declination)))
        minutes = 720 - 4 * lon - equation + 4 * hour_angle + offset * 60
    return round(minutes)


def breaks(walking):
    return round(walking * 15 / 120 / 5) * 5


def latest_start(set_minutes, walking):
    return (set_minutes - walking - breaks(walking) - RESERVE_MINUTES) // 5 * 5


def clock(minutes):
    return f'{minutes // 60}:{minutes % 60:02d}'


def fetch():
    routes = {}
    for name, (_, stops) in LOOPS.items():
        line = '|'.join('%s,%s' % p for p in stops + stops[:1])
        url = f'https://brouter.de/brouter?lonlats={line}&profile=hiking-mountain&alternativeidx=0&format=geojson'
        route = json.loads(subprocess.check_output(['curl', '-sf', '--max-time', '90', url]))['features'][0]
        routes[name] = {'calculated': dt.date.today().isoformat(), 'url': url,
                        'metres': int(route['properties']['track-length']),
                        'climb': int(route['properties']['filtered ascend']),
                        'track': [c[:2] for c in route['geometry']['coordinates']]}
        time.sleep(3)
    (DATA / 'routes.json').write_text(json.dumps(routes, separators=(',', ':')))


if __name__ == '__main__':
    if '--fetch' in sys.argv:
        fetch()
    routes = json.loads((DATA / 'routes.json').read_text())
    with open(DATA / 'latest_start.csv', 'w', newline='') as output:
        rows = csv.writer(output, lineterminator='\n')
        rows.writerow(['loop', 'date', 'km', 'miles', 'climb_m', 'climb_ft', 'walking', 'breaks_min', 'sunset',
                       'latest_start', 'halfway_by'])
        for name, (offset, stops) in LOOPS.items():
            route = routes[name]
            km, climb = route['metres'] / 1000, route['climb']
            walking = walking_minutes(km, climb)
            print(f'{name}: {km:.1f} km ({km / 1.609344:.1f} mi), {climb} m ({climb * 3.28084:.0f} ft), '
                  f'{clock(walking)} h walking, {breaks(walking)} min breaks')
            for date in DATES:
                sets = sunset(date, *stops[0], offset)
                start = latest_start(sets, walking)
                rows.writerow([name, date, f'{km:.1f}', f'{km / 1.609344:.1f}', climb, round(climb * 3.28084),
                               clock(walking), breaks(walking), clock(sets), clock(start),
                               clock(start + (walking + breaks(walking)) // 2)])
                print(f'  {date}  sunset {clock(sets)}  start {clock(start)}')
