"""The German film shows the German test case: "about 12 km" from Bad Schandau, 19.4 km on mapped paths.

Uses the renderer setup, palette and flat() of make_map_assets.py.
Run: python tools/make_german_assets.py <tile-cache-dir>  ->  assets/schandau.jpg, assets/maps.de.json
"""
import json, os
_f = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make_map_assets.py')
exec(compile(open(_f).read().split('G = os.path.join(LAND')[0], _f, 'exec'))      # setup only, no asset builds
R.COL['wetland'] = (226, 237, 224); R.COL['residential'] = (232, 234, 226)
route = os.path.join(LAND, 'evidence', 'ai-route-check', 'routes', 'de-schandau-loop.claude.json')
m = flat('schandau', [route], 1180, 900, (130, 150, 1050, 750), rs=1.6)
# keep whole, readable names: no labels cut by the frame, none under the route or another name
m['labels'] = [l for l in m['labels'] if l['x'] > 80 and l['t'] not in ('Carolafelsen', 'Hohe Liebe', 'Hoher Torstein')]
for l in m['labels']:
    if l['t'] == 'Bad Schandau': l['y'], l['x'] = round(l['y'] + 62, 1), round(l['x'] - 50, 1)
json.dump({'schandau': m}, open(os.path.join(OUT, 'maps.de.json'), 'w'), separators=(',', ':'), ensure_ascii=False)
print(m['km'], m['up'], [(l['t'], l['k'], l['x'], l['y']) for l in m['labels']])
