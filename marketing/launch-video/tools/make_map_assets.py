"""Build the map assets for the launch video from the landing page's routed example routes.

Uses the landing page renderer (OpenFreeMap vector tiles, OpenStreetMap data; AWS Terrain Tiles)
and the routed GeoJSON checked in next to it. Run: python tools/make_map_assets.py <tile-cache-dir>
"""
import json, math, os, sys, io
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
LAND = os.path.join(ROOT, '..', '..', 'wanderful-landing-trail-buddy')
sys.path.insert(0, os.path.join(LAND, 'route-maps'))
import render as R
R.HERE = os.path.abspath(sys.argv[1])          # tile cache stays out of the repository
OUT = os.path.join(ROOT, 'assets'); os.makedirs(OUT, exist_ok=True)

def props(f):
    p = json.load(open(f))['features'][0]
    return p['geometry']['coordinates'], int(p['properties']['track-length']), int(p['properties']['filtered ascend'])

# Brand-tinted map colours: same data, calmer mint palette than the app's Apple Maps base.
R.LAND = (240, 243, 233)
R.COL.update(wood=(203, 226, 199), grass=(222, 236, 214), water=(160, 208, 226), rock=(231, 231, 224))

def flat(key, files, w, h, fit, rs=2.0, tag=None):
    R.HW, R.HH, R.FIT, R.RS = w, h, fit, rs
    days = []; km = up = 0
    for f in files:
        c, L, A = props(f); days.append(c); km += L; up += A
    v, labels, _ = R.render(key, days, OUT)
    paths = [[[round(q, 1) for q in v.ll(lon, lat)] for lon, lat, *_ in d] for d in days]
    allc = [c for d in days for c in d]
    dist = [0]
    for a, b in zip(allc, allc[1:]):
        la1, la2 = math.radians(a[1]), math.radians(b[1]); dlo = math.radians(b[0] - a[0])
        s = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin(dlo / 2) ** 2
        dist.append(dist[-1] + 12742000 * math.asin(math.sqrt(s)))
    n = 160; prof = [round(float(np.interp(dist[-1] * k / (n - 1), dist, [c[2] for c in allc])), 1) for k in range(n)]
    keep = []
    for l in labels:
        if any(abs(l['x'] - q['x']) < 70 and abs(l['y'] - q['y']) < 22 or l['t'] == q['t'] for q in keep): continue
        keep.append({k: (round(x, 1) if isinstance(x, float) else x) for k, x in l.items()})
    return dict(w=w, h=h, paths=paths, km=round(km / 1000, 1), up=up, prof=prof, labels=keep[:14])

G = os.path.join(LAND, 'route-maps', 'routes'); E = os.path.join(LAND, 'evidence', 'ai-route-check', 'routes')
data = {}
for shape in ('loop', 'ab', 'multi'):
    for act in ('hike', 'run', 'ride'):
        fs = sorted(os.path.join(G, f) for f in os.listdir(G) if f.startswith(f'{shape}_{act}_'))
        data[f'{shape}_{act}'] = flat(f'{shape}_{act}', fs, 402, 450, (34, 140, 368, 360))
        print(shape, act, data[f'{shape}_{act}']['km'], data[f'{shape}_{act}']['up'])
# The Edale DEM has survey seams at this zoom: keep only a hint of shading.
_hs, _dem = R.hillshade, R.load_dem
def _soft(v, W, H):
    from PIL import ImageFilter
    e = _dem(v, W, H); lo, hi = e.min(), e.max()
    im = Image.fromarray(((e - lo) / (hi - lo) * 65535).astype('<i4'), 'I').resize((W // 6, H // 6), Image.BICUBIC)
    a = np.asarray(im).astype(np.float32); k = np.exp(-np.linspace(-2, 2, 15) ** 2); k /= k.sum()
    pad = np.pad(a, 7, mode='edge')
    pad = np.apply_along_axis(lambda r: np.convolve(r, k, 'valid'), 1, pad); pad = np.apply_along_axis(lambda c: np.convolve(c, k, 'valid'), 0, pad)
    return np.asarray(Image.fromarray(pad).resize((W, H), Image.BICUBIC)) / 65535 * (hi - lo) + lo
R.load_dem = _soft; R.hillshade = lambda e, m: 1 + (_hs(e, m) - 1) * .7
R.COL['wetland'] = (226, 237, 224); R.COL['residential'] = (232, 234, 226)
data['edale'] = flat('edale', [os.path.join(E, 'en-edale-loop.claude.json')], 1180, 900, (130, 130, 1050, 770), rs=1.6)
R.load_dem, R.hillshade = _dem, _hs

# The 24 checked AI answers: outline of the recalculated route plus our verdict
res = {r['id']: r for r in json.load(open(os.path.join(LAND, 'evidence', 'ai-route-check', 'results.json')))}
checks = []
for k, r in res.items():
    f = os.path.join(E, k + '.json'); line = []
    if os.path.exists(f):
        c = json.load(open(f))['features'][0]['geometry']['coordinates']; m = [R.merc(x[0], x[1]) for x in c[::max(1, len(c) // 90)]]
        xs, ys = [q[0] for q in m], [q[1] for q in m]; span = max(max(xs) - min(xs), max(ys) - min(ys)) or 1
        ox, oy = (span - (max(xs) - min(xs))) / 2, (span - (max(ys) - min(ys))) / 2
        line = [[round((x - min(xs) + ox) / span * 100, 1), round((max(ys) - y + oy) / span * 100, 1)] for x, y in m]
    checks.append(dict(id=k, verdict=r['verdict'], km=r['km'], line=line))
data['checks'] = checks

json.dump(data, open(os.path.join(OUT, 'maps.json'), 'w'), separators=(',', ':'), ensure_ascii=False)

# 3D terrain around Eibsee and the Zugspitze: height grid + draped map
c, *_ = props(os.path.join(G, 'loop_hike_d1.json'))
pts = [R.merc(lon, lat) for lon, lat, *_ in c]
cx = sum(p[0] for p in pts) / len(pts); cy = sum(p[1] for p in pts) / len(pts)
half = 9800                                     # mercator metres; about 13 km across on the ground
box = [(cx - half, cy - half * 1.25), (cx + half, cy + half * .75)]
R.HW = R.HH = 1024; R.FIT = (0, 0, 1024, 1024); R.RS = 3.0; R.SS = 1
def unmerc(X, Y): return X * 360 / R.C, math.degrees(math.atan(math.sinh(Y * 2 * math.pi / R.C)))
corner = [[*unmerc(*box[0]), 0], [*unmerc(*box[1]), 0]]
hs = R.hillshade; R.hillshade = lambda e, m: 1 + (hs(e, m) - 1) * .45    # the 3D light does most of the shading
v, labels, zd = R.render('terrain', [corner], OUT)
R.RS = .5
e = R.load_dem(v, 512, 512)
np.clip((e - 600) * 20, 0, 65535).astype('<u2').tofile(os.path.join(OUT, 'terrain.u16'))
route = []
for lon, lat, z in c:
    x, y = v.ll(lon, lat); route.append([round(x / 1024, 5), round(y / 1024, 5), z])
peaks = [{'t': l['t'], 'e': l.get('e'), 'k': l['k'], 'x': round(l['x'] / 1024, 4), 'y': round(l['y'] / 1024, 4)} for l in labels if l['k'] in ('peak', 'water', 'vil', 'town')]
# every mapped path, track and small road around the lake, for the "paths that exist" shot
R.HW = R.HH = 1024; half2 = 3600
c0, c1 = (cx - half2, cy - half2), (cx + half2, cy + half2)
class Near:                                     # load z14 tiles for a smaller window, in the big view's coordinates
    pass
near = Near(); near.__dict__.update(v.__dict__); near.z = 14.3; near.pt = v.pt
near.bounds = lambda margin=0: (c0[0], c0[1], c1[0], c1[1])
_, feats = R.load_vector(near)
net = []
for ln, p, (k, g) in feats:
    if ln == 'transportation' and k == 'line' and p.get('class') in ('path', 'track', 'service', 'minor', 'tertiary', 'secondary'):
        for l in g:
            if len(l) > 1: net.append([1 if p['class'] in ('path', 'track') else 2, [[round(x / 1024, 5), round(y / 1024, 5)] for x, y in l]])
json.dump(net, open(os.path.join(OUT, 'network.json'), 'w'), separators=(',', ':'))
print('network', len(net), sum(len(n[1]) for n in net))
json.dump(dict(n=512, base=600, scale=20, metres=1024 / v.s * v.coslat, route=route, places=peaks), open(os.path.join(OUT, 'terrain.json'), 'w'), separators=(',', ':'), ensure_ascii=False)
print('terrain', e.min(), e.max(), 'metres', 1024 / v.s * v.coslat, 'zoom', zd, len(peaks))
