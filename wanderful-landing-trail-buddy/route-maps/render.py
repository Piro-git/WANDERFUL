"""Render real example routes as the app's route-detail hero map.

Base map: OpenFreeMap vector tiles (OpenMapTiles schema, OSM data) + terrain
shading from AWS Terrain Tiles (terrarium). Output per route: a JPEG base map and
an overlay spec (route path, markers, labels) in hero points (402 x 450 pt).
"""
import gzip, io, json, math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import mapbox_vector_tile

HERE = os.path.dirname(os.path.abspath(__file__))
C = 40075016.686
HW, HH = 402, 450                 # hero size in pt
FIT = (34, 140, 368, 360)         # route fit rect (x0, y0, x1, y1) in pt
RS = 1.5                          # raster px per pt
SS = 2                            # supersampling for fills/lines
TILES = 'https://tiles.openfreemap.org/planet/20261115_080022_pt/{z}/{x}/{y}.pbf'
DEM = 'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'

def merc(lon, lat):
    x = lon * C / 360.0
    y = math.log(math.tan(math.pi / 4 + math.radians(lat) / 2)) * C / (2 * math.pi)
    return x, y

def fetch(url, path):
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        subprocess.run(['curl', '-s', '--compressed', '--max-time', '60', '-A', 'static-map-build/1.0', '-o', path, url], check=False)
    return open(path, 'rb').read() if os.path.exists(path) else b''

class View:
    def __init__(self, pts_merc):
        xs = [p[0] for p in pts_merc]; ys = [p[1] for p in pts_merc]
        bw, bh = max(xs) - min(xs), max(ys) - min(ys)
        fw, fh = FIT[2] - FIT[0], FIT[3] - FIT[1]
        s = min(fw / max(bw, 1), fh / max(bh, 1))
        zmax = 15.2
        s = min(s, 256 * 2 ** zmax / C)
        self.s = s                                   # pt per merc meter
        self.z = math.log2(s * C / 256)
        self.cx = (min(xs) + max(xs)) / 2
        self.cy = (min(ys) + max(ys)) / 2
        self.fx = (FIT[0] + FIT[2]) / 2
        self.fy = (FIT[1] + FIT[3]) / 2
        lat = math.degrees(math.atan(math.sinh(self.cy * 2 * math.pi / C)))
        self.coslat = math.cos(math.radians(lat))

    def pt(self, X, Y):
        return self.fx + (X - self.cx) * self.s, self.fy - (Y - self.cy) * self.s

    def to_merc(self, px, py):
        return self.cx + (px - self.fx) / self.s, self.cy - (py - self.fy) / self.s

    def ll(self, lon, lat):
        return self.pt(*merc(lon, lat))

    def bounds(self, margin=0):
        x0, y1 = self.to_merc(-margin, -margin)
        x1, y0 = self.to_merc(HW + margin, HH + margin)
        return x0, y0, x1, y1

def tile_range(view, z):
    x0, y0, x1, y1 = view.bounds(margin=20)
    n = 2 ** z
    tx0 = int((x0 / C + 0.5) * n); tx1 = int((x1 / C + 0.5) * n)
    ty0 = int((0.5 - y1 / C) * n); ty1 = int((0.5 - y0 / C) * n)
    return [(x, y) for x in range(tx0, tx1 + 1) for y in range(ty0, ty1 + 1)]

def load_vector(view):
    zd = max(8, min(14, int(math.floor(view.z))))
    feats = []
    for tx, ty in tile_range(view, zd):
        raw = fetch(TILES.format(z=zd, x=tx, y=ty), f'{HERE}/tiles/v{zd}/{tx}_{ty}.pbf')
        if not raw:
            continue
        if raw[:2] == b'\x1f\x8b':
            raw = gzip.decompress(raw)
        dec = mapbox_vector_tile.decode(raw, default_options={'y_coord_down': True})
        n = 2 ** zd
        for lname, layer in dec.items():
            ext = layer.get('extent', 4096)
            def tr(c, tx=tx, ty=ty, ext=ext):
                fx = (tx + c[0] / ext) / n; fy = (ty + c[1] / ext) / n
                return view.pt((fx - 0.5) * C, (0.5 - fy) * C)
            for f in layer['features']:
                g = f['geometry']; t = g['type']; co = g['coordinates']
                if t == 'Point': geo = ('pt', [tr(co)])
                elif t == 'MultiPoint': geo = ('pt', [tr(c) for c in co])
                elif t == 'LineString': geo = ('line', [[tr(c) for c in co]])
                elif t == 'MultiLineString': geo = ('line', [[tr(c) for c in l] for l in co])
                elif t == 'Polygon': geo = ('poly', [[[tr(c) for c in r] for r in co]])
                elif t == 'MultiPolygon': geo = ('poly', [[[tr(c) for c in r] for r in p] for p in co])
                else: continue
                feats.append((lname, f['properties'], geo))
    return zd, feats

def load_dem(view, W, H):
    zdem = max(7, min(13, int(round(view.z + math.log2(RS)))))
    n = 2 ** zdem
    tiles = tile_range(view, zdem)
    txs = sorted({t[0] for t in tiles}); tys = sorted({t[1] for t in tiles})
    mosaic = np.zeros((len(tys) * 256, len(txs) * 256), dtype=np.float32)
    for i, ty in enumerate(tys):
        for j, tx in enumerate(txs):
            raw = fetch(DEM.format(z=zdem, x=tx, y=ty), f'{HERE}/tiles/d{zdem}/{tx}_{ty}.png')
            a = np.asarray(Image.open(io.BytesIO(raw)).convert('RGB')).astype(np.float32)
            mosaic[i * 256:(i + 1) * 256, j * 256:(j + 1) * 256] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
    # output pixel centres -> mosaic pixel coordinates
    px = (np.arange(W) + 0.5) / RS; py = (np.arange(H) + 0.5) / RS
    X = view.cx + (px - view.fx) / view.s
    Y = view.cy - (py - view.fy) / view.s
    gx = ((X / C + 0.5) * n - txs[0]) * 256 - 0.5
    gy = ((0.5 - Y / C) * n - tys[0]) * 256 - 0.5
    GX, GY = np.meshgrid(gx, gy)
    x0 = np.clip(np.floor(GX).astype(int), 0, mosaic.shape[1] - 2); y0 = np.clip(np.floor(GY).astype(int), 0, mosaic.shape[0] - 2)
    fx = np.clip(GX - x0, 0, 1); fy = np.clip(GY - y0, 0, 1)
    e = (mosaic[y0, x0] * (1 - fx) * (1 - fy) + mosaic[y0, x0 + 1] * fx * (1 - fy)
         + mosaic[y0 + 1, x0] * (1 - fx) * fy + mosaic[y0 + 1, x0 + 1] * fx * fy)
    return e

def hillshade(e, mpp):
    # light smoothing so DEM steps don't show
    k = np.array([1, 4, 6, 4, 1], dtype=np.float32); k /= k.sum()
    e = np.apply_along_axis(lambda r: np.convolve(r, k, mode='same'), 1, e)
    e = np.apply_along_axis(lambda c: np.convolve(c, k, mode='same'), 0, e)
    dzdy, dzdx = np.gradient(e, mpp)
    ex = 1.6 if mpp > 60 else 1.25
    nx, ny, nz = -dzdx * ex, -dzdy * ex, np.ones_like(e)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    out = np.zeros_like(e)
    # multi-directional: NW strong, W and N softer
    for (lx, ly, w) in ((-1, -1, 0.6), (-1, 0.3, 0.2), (0.2, -1, 0.2)):
        alt = math.radians(45); l = math.hypot(lx, ly)
        L = (math.cos(alt) * lx / l, math.cos(alt) * ly / l, math.sin(alt))
        out += w * (nx * L[0] + ny * L[1] + nz * L[2]) / norm
    return out / math.sin(math.radians(45))   # flat == 1

LAND = (242, 241, 235)
COL = {
    'wood': (214, 230, 205), 'grass': (228, 237, 220), 'farmland': (236, 238, 226), 'wetland': (220, 233, 226),
    'rock': (232, 229, 224), 'ice': (248, 251, 253), 'sand': (240, 236, 222), 'residential': (234, 232, 228),
    'water': (174, 210, 236),
}

def fill_layer(img_size, polys):
    W, H = img_size
    m = Image.new('L', (W * SS, H * SS), 0)
    d = ImageDraw.Draw(m)
    for rings in polys:
        for i, r in enumerate(rings):
            if len(r) < 3: continue
            d.polygon([(x * RS * SS, y * RS * SS) for x, y in r], fill=0 if i else 255)
    return np.asarray(m.resize((W, H), Image.BOX)).astype(np.float32) / 255

def composite(base, mask, color, alpha=1.0):
    a = (mask * alpha)[..., None]
    return base * (1 - a) + np.array(color, dtype=np.float32) * a

def render(key, days, outdir):
    pts = [merc(lon, lat) for d in days for lon, lat, *_ in d]
    v = View(pts)
    W, H = int(HW * RS), int(HH * RS)
    zd, feats = load_vector(v)
    img = np.zeros((H, W, 3), dtype=np.float32) + np.array(LAND, dtype=np.float32)

    groups = {}
    for lname, props, (kind, geo) in feats:
        if kind != 'poly': continue
        cls = props.get('class')
        if lname == 'landcover' and cls in COL: groups.setdefault(cls, []).extend(geo)
        elif lname == 'landuse' and cls == 'residential': groups.setdefault('residential', []).extend(geo)
        elif lname == 'water': groups.setdefault('water', []).extend(geo)
    for cls in ('farmland', 'grass', 'wetland', 'residential', 'sand', 'rock', 'wood', 'ice'):
        if cls in groups:
            img = composite(img, fill_layer((W, H), groups[cls]), COL[cls], 0.92 if cls == 'wood' else 1)

    mpp = (1 / (v.s * RS)) * v.coslat
    e = load_dem(v, W, H)
    hs = hillshade(e, mpp)
    shadow = np.clip(1 - hs, 0, 1); light = np.clip(hs - 1, 0, 0.6)
    img = img * (1 - 0.5 * shadow[..., None])
    img = img + (255 - img) * (0.35 * light[..., None])

    if 'water' in groups:
        img = composite(img, fill_layer((W, H), groups['water']), COL['water'])

    canvas = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).resize((W * SS, H * SS), Image.BICUBIC)
    d = ImageDraw.Draw(canvas)
    def line(geo, width_pt, color, dash=None):
        w = max(1, int(round(width_pt * RS * SS)))
        for l in geo:
            p = [(x * RS * SS, y * RS * SS) for x, y in l]
            if len(p) < 2: continue
            if dash:
                on, off = dash[0] * RS * SS, dash[1] * RS * SS
                for a, b in zip(p, p[1:]):
                    seg = math.hypot(b[0] - a[0], b[1] - a[1]); t = 0
                    while t < seg:
                        t2 = min(seg, t + on)
                        d.line([(a[0] + (b[0] - a[0]) * t / seg, a[1] + (b[1] - a[1]) * t / seg),
                                (a[0] + (b[0] - a[0]) * t2 / seg, a[1] + (b[1] - a[1]) * t2 / seg)], fill=color, width=w)
                        t = t2 + off
            else:
                d.line(p, fill=color, width=w, joint='curve')
    # waterways
    for lname, props, (kind, geo) in feats:
        if lname == 'waterway' and kind == 'line':
            cls = props.get('class')
            if cls == 'river': line(geo, 1.6 if v.z > 11 else 1.0, COL['water'])
            elif cls in ('stream',) and v.z >= 12.5: line(geo, 0.7, (184, 214, 236))
    # roads
    big = v.z < 11.5
    order = [('path', 0), ('track', 1), ('rail', 2), ('minor', 3), ('service', 3), ('tertiary', 4), ('secondary', 5), ('primary', 6), ('trunk', 7), ('motorway', 8)]
    rank = dict(order)
    roads = [(rank.get(p.get('class'), -1), p, g) for ln, p, (k, g) in feats if ln == 'transportation' and k == 'line']
    roads.sort(key=lambda r: r[0])
    widths = {'motorway': 3.2, 'trunk': 3.0, 'primary': 2.6, 'secondary': 2.3, 'tertiary': 1.9, 'minor': 1.4, 'service': 1.0}
    if big:
        widths = {k: w * 0.62 for k, w in widths.items()}
    # casings first
    for r, p, g in roads:
        cls = p.get('class')
        if cls in widths and not (big and cls in ('minor', 'service')):
            line(g, widths[cls] + 0.9, (205, 202, 194) if cls not in ('motorway', 'trunk') else (222, 200, 150))
    for r, p, g in roads:
        cls = p.get('class')
        if cls == 'path' and v.z >= 12.2:
            line(g, 0.75, (150, 138, 116), dash=(2.6, 1.8))
        elif cls == 'track' and v.z >= 11.8:
            line(g, 0.8, (255, 255, 255))
        elif cls == 'rail' and v.z >= 10:
            line(g, 0.9, (182, 180, 176))
        elif cls == 'aerialway' and v.z >= 11.5:
            line(g, 0.7, (120, 118, 114))
        elif cls in widths and not (big and cls in ('minor', 'service')):
            line(g, widths[cls], (253, 240, 196) if cls in ('motorway', 'trunk') else (255, 255, 255))
    out = canvas.resize((W, H), Image.LANCZOS)
    os.makedirs(outdir, exist_ok=True)
    out.save(f'{outdir}/{key}.jpg', quality=78, optimize=True, progressive=True)

    # labels
    labels = []
    for lname, props, (kind, geo) in feats:
        name = props.get('name')
        if not name: continue
        if kind == 'pt': x, y = geo[0]
        elif kind == 'line' and lname == 'water_name':
            l = max(geo, key=len); x, y = l[len(l) // 2]
        else: continue
        if not (8 < x < HW - 8 and 60 < y < HH - 40): continue
        if lname == 'place':
            cls = props.get('class')
            pr = {'city': 0, 'town': 1, 'village': 2, 'suburb': 4, 'hamlet': 5}.get(cls)
            if pr is None or (cls in ('hamlet', 'suburb') and v.z < 13) or (cls == 'village' and v.z < 10.5): continue
            labels.append({'t': name, 'x': x, 'y': y, 'k': 'town' if pr <= 1 else 'vil', 'p': pr + (props.get('rank') or 10) / 100})
        elif lname == 'mountain_peak' and props.get('class', 'peak') == 'peak':
            ele = props.get('ele')
            if not ele: continue
            labels.append({'t': name, 'x': x, 'y': y, 'k': 'peak', 'e': int(ele), 'p': 3 - ele / 10000})
        elif lname == 'water_name':
            labels.append({'t': name, 'x': x, 'y': y, 'k': 'water', 'p': 1.5})
    labels.sort(key=lambda l: l['p'])
    return v, labels, zd

if __name__ == '__main__':
    pass
