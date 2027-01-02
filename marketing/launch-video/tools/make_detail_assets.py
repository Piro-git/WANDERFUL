"""Second asset pass: large-scale guidance map of the Eibsee shore and a contour-line backdrop.
Run after make_map_assets.py: python tools/make_detail_assets.py <tile-cache-dir>"""
import json, math, os, sys
import numpy as np, contourpy
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); OUT = os.path.join(ROOT, 'assets')
LAND = os.path.join(ROOT, '..', '..', 'wanderful-landing-trail-buddy')
sys.path.insert(0, os.path.join(LAND, 'route-maps'))
import render as R
R.HERE = os.path.abspath(sys.argv[1])
R.LAND = (240, 243, 233); R.COL.update(wood=(203, 226, 199), grass=(222, 236, 214), water=(160, 208, 226), rock=(231, 231, 224))
c = json.load(open(os.path.join(LAND, 'route-maps/routes/loop_hike_d1.json')))['features'][0]['geometry']['coordinates']
seg = c[int(len(c) * .30):int(len(c) * .62)]                       # north-west shore
m = [R.merc(x[0], x[1]) for x in seg]; cx = sum(p[0] for p in m) / len(m); cy = sum(p[1] for p in m) / len(m)
SIZE = 2400; half = 1500
def un(X, Y): return X * 360 / R.C, math.degrees(math.atan(math.sinh(Y * 2 * math.pi / R.C)))
R.HW = R.HH = SIZE; R.FIT = (0, 0, SIZE, SIZE); R.RS = 1.4; R.SS = 2
_v = R.View
class V(_v):
    def __init__(self, p):
        super().__init__(p); s = SIZE / (2 * half); self.cx, self.cy, self.s = cx, cy, s; self.z = math.log2(s * R.C / 256)
R.View = V
from scipy.ndimage import gaussian_filter
dem = R.load_dem; R.load_dem = lambda *a: (lambda r: gaussian_filter(r, 34) if isinstance(r, np.ndarray) else tuple(gaussian_filter(x, 34) if isinstance(x, np.ndarray) and x.ndim == 2 else x for x in r))(dem(*a))
hs = R.hillshade; R.hillshade = lambda e, k: 1 + (hs(e, k) - 1) * .8
v, labels, zd = R.render('guide', [[[*un(cx - half, cy - half), 0], [*un(cx + half, cy + half), 0]]], OUT)
path = [[round(q, 1) for q in v.ll(x[0], x[1])] for x in c]
json.dump(dict(size=SIZE, mpp=v.coslat / v.s, path=path), open(os.path.join(OUT, 'guide.json'), 'w'), separators=(',', ':'))
print('guide', zd, v.z, 'm per pt', v.coslat / v.s)
# contour backdrop from the real terrain
e = np.fromfile(os.path.join(OUT, 'terrain.u16'), '<u2').reshape(512, 512).astype(np.float32) / 20 + 600
k = np.exp(-np.linspace(-2, 2, 13) ** 2); k /= k.sum()
for _ in range(2): e = np.apply_along_axis(lambda r: np.convolve(r, k, 'same'), 1, e); e = np.apply_along_axis(lambda r: np.convolve(r, k, 'same'), 0, e)
e = e[150:438, 0:512]
gen = contourpy.contour_generator(z=e); d = ''
for lv in np.arange(820, 2800, 90):
    for l in gen.lines(float(lv)):
        if len(l) < 40: continue
        l = l[::4]; d += 'M' + 'L'.join(f'{x / 511 * 1920:.0f} {y / 287 * 1080:.0f}' for x, y in l)
open(os.path.join(OUT, 'contours.txt'), 'w').write(d); print('contours', len(d))
