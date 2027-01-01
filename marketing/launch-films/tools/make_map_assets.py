"""Build the Ilsenburg map for the films: base picture, mapped paths and the three calculated routes.

Uses the landing page renderer (OpenFreeMap vector tiles, OpenStreetMap data; AWS Terrain Tiles).
The routes come from the planning design file, which carries openrouteservice results.
Run: python tools/make_map_assets.py <tile-cache-dir> <mockups.html>
"""
import json, math, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, '..', '..', 'wanderful-landing-trail-buddy', 'route-maps'))
import render as R
R.HERE = os.path.abspath(sys.argv[1]); OUT = os.path.join(ROOT, 'assets'); C = R.C
html = open(sys.argv[2]).read(); D, _ = json.JSONDecoder().raw_decode(html[html.index('const D=') + 8:])

# The design's map units are web mercator, pinned by three stops with known coordinates.
stops = {'F': (10.642847, 51.82842), 'K': (10.670875, 51.827458), 'I': (10.6667, 51.8442)}
mf, mk = R.merc(*stops['F']), R.merc(*stops['K']); pf, pk = D['p']['F'], D['p']['K']
s = (pk[0] - pf[0]) / (mk[0] - mf[0]); tx, ty = pf[0] - mf[0] * s, pf[1] + mf[1] * s
X, Y = R.merc(*stops['I']); sy = (pf[1] - D['p']['I'][1]) / (Y - mf[1]); ty = pf[1] + mf[1] * sy
print('check Karlsklippe', round(ty - mk[1] * sy, 1), pk[1], 'scale', round(sy / s, 4))

x0, y0, W, H = -140, 0, 1060, 760               # window in design units
class View(R.View):
    def __init__(self, _):
        self.s = s; self.z = 14.05; self.coslat = math.cos(math.radians(51.84)); self.fx = self.fy = 0; self.cx, self.cy = self.to_merc(0, 0)
    def pt(self, X, Y): return X * s + tx - x0, ty - Y * sy - y0
    def to_merc(self, px, py): return (px + x0 - tx) / s, (ty - py - y0) / sy
R.View = View; R.HW, R.HH, R.RS = W, H, 3.4
R.LAND = (243, 245, 232); R.COL.update(wood=(203, 228, 192), grass=(224, 238, 212), water=(150, 208, 232), rock=(231, 231, 222), residential=(236, 234, 224), farmland=(240, 242, 226))
hs = R.hillshade; R.hillshade = lambda e, m: 1 + (hs(e, m) - 1) * .8
v, labels, zd = R.render('ilsenburg', [[(*stops['F'], 0)]], OUT)
_, feats = R.load_vector(v); net = []
for ln, p, (k, g) in feats:
    if ln == 'transportation' and k == 'line' and p.get('class') in ('path', 'track', 'service', 'minor', 'tertiary', 'secondary'):
        for l in g:
            if len(l) > 1: net.append([1 if p['class'] in ('path', 'track') else 2, [[round(x + x0, 1), round(y + y0, 1)] for x, y in l]])
def km(d):
    q = [tuple(map(float, a.split())) for a in re.split('[ML]', d)[1:]]; t = 0
    for a, b in zip(q, q[1:]):
        la = math.radians(math.degrees(math.atan(math.sinh((ty - b[1]) / sy * 2 * math.pi / C)))); t += math.hypot(b[0] - a[0], b[1] - a[1]) / s * math.cos(la)
    return round(t / 1000, 2)
print({k: km(d) for k, d in D['d'].items()}, 'paths', len(net), 'zoom', zd)
json.dump(dict(box=[x0, y0, W, H], d=D['d'], old=D['old'], neu=D['neu'], st=D['st'], p=D['p'], ic=D['ic'], stat=D['stat'], net=net, labels=[dict(l, x=round(l['x'] + x0, 1), y=round(l['y'] + y0, 1)) for l in labels]), open(os.path.join(OUT, 'ilsenburg.json'), 'w'), separators=(',', ':'), ensure_ascii=False)
