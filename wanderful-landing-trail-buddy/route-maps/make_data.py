import base64, json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from render import render, merc, HW, HH

R = {
 'loop': {
  'hike': dict(files=['routes/loop_hike_d1.json'], name='Eibsee Loop', place='Grainau, Germany'),
  'run':  dict(files=['routes/loop_run_d1.json'], name='Seebensee Loop', place='Ehrwald, Austria'),
  'ride': dict(files=['routes/loop_ride_d1.json'], name='Eibsee Ride', place='Garmisch-Partenkirchen, Germany'),
 },
 'ab': {
  'hike': dict(files=['routes/ab_hike_d1.json'], name='Ehrwalder Alm to Leutasch', place='Ehrwald, Austria'),
  'run':  dict(files=['routes/ab_run_d1.json'], name='Ehrwald to Eibsee', place='Ehrwald, Austria'),
  'ride': dict(files=['routes/ab_ride_d1.json'], name='Ehrwald to Garmisch', place='Ehrwald, Austria'),
 },
 'multi': {
  'hike': dict(files=['routes/multi_hike_d1.json', 'routes/multi_hike_d2.json', 'routes/multi_hike_d3.json'],
               name='Zugspitze Hut Tour', place='Ehrwald, Austria', stays=['Coburger Hütte', 'Knorrhütte'],
               days=[('Ehrwald to Coburger Hütte', 'Up past Ehrwalder Alm and Seebensee. Night at the hut.'),
                     ('Coburger Hütte to Knorrhütte', 'Back past Seebensee, then over the Gatterl pass.'),
                     ('Knorrhütte to Garmisch', 'Down the Reintal and through the Partnach Gorge.')]),
  'run':  dict(files=['routes/multi_run_d1.json', 'routes/multi_run_d2.json'],
               name='Reintal Crossing', place='Garmisch-Partenkirchen, Germany', stays=['Reintalangerhütte'],
               days=[('Garmisch to Reintalangerhütte', 'Through the Partnach Gorge and up the Reintal.'),
                     ('Reintalangerhütte to Ehrwald', 'Up to Knorrhütte, over the Gatterl, down past Ehrwalder Alm.')]),
  'ride': dict(files=['routes/multi_ride_d1.json', 'routes/multi_ride_d2.json'],
               name='Around the Wetterstein', place='Ehrwald, Austria', stays=['Mittenwald'],
               days=[('Ehrwald to Mittenwald', 'Via Garmisch-Partenkirchen. Night in Mittenwald.'),
                     ('Mittenwald to Ehrwald', 'Via Leutasch and the Gaistal valley.')]),
 },
}

def hav(a, b):
    la1, la2 = math.radians(a[1]), math.radians(b[1])
    dla, dlo = la2 - la1, math.radians(b[0] - a[0])
    h = math.sin(dla / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin(dlo / 2) ** 2
    return 6371000 * 2 * math.asin(math.sqrt(h))

def dp(pts, eps):
    if len(pts) < 3: return pts
    keep = [False] * len(pts); keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        i, j = stack.pop()
        ax, ay = pts[i]; bx, by = pts[j]
        dx, dy = bx - ax, by - ay; L = math.hypot(dx, dy) or 1e-9
        best, bi = -1, -1
        for k in range(i + 1, j):
            px, py = pts[k]
            d = abs(dy * px - dx * py + bx * ay - by * ax) / L if L > 1e-9 else math.hypot(px - ax, py - ay)
            if d > best: best, bi = d, k
        if best > eps:
            keep[bi] = True; stack += [(i, bi), (bi, j)]
    return [p for p, k in zip(pts, keep) if k]

fmt = lambda n: f'{n:,}'
def dur(h):
    m = int(round(h * 60)); return f'{m // 60}:{m % 60:02d} h'
def hours(act, km, up):
    return {'hike': km / 4 + up / 600, 'run': km / 9 + up / 700, 'ride': km / 18 + up / 600}[act]

def props(f):
    p = json.load(open(f))['features'][0]
    return p['geometry']['coordinates'], int(p['properties']['track-length']), int(p['properties']['filtered ascend'])

def landmarks(coords):
    meas = []; dist = 0
    for i, c in enumerate(coords):
        if i: dist += hav(coords[i - 1], c)
        meas.append((dist, c[2]))
    summit = max(meas, key=lambda m: m[1])
    steep = None; end = 0
    for s in range(len(meas)):
        end = max(end, s)
        while end < len(meas) - 1 and meas[end][0] - meas[s][0] < 1000: end += 1
        if meas[end][0] - meas[s][0] < 500: break
        g = meas[end][1] - meas[s][1]
        if g > (steep[1] if steep else 0): steep = (meas[s][0], g)
    cap = f'Highest point {fmt(int(round(summit[1])))} m at km {summit[0] / 1000:.1f}'
    if steep and steep[1] >= 40: cap += f' · steepest climb from km {steep[0] / 1000:.1f}'
    # profile: 64 samples by distance
    total = meas[-1][0]; prof = []; j = 0
    for k in range(64):
        t = total * k / 63
        while j < len(meas) - 2 and meas[j + 1][0] < t: j += 1
        (d0, e0), (d1, e1) = meas[j], meas[j + 1]
        f = 0 if d1 == d0 else (t - d0) / (d1 - d0)
        prof.append(round(e0 + (e1 - e0) * f))
    return cap, prof

def text_box(x, y, t, size, k):
    w = len(t) * size * 0.56 + 6; h = size * 1.25
    if k == 'peak': h += size * 1.1
    return (x - w / 2, y - h / 2, x + w / 2, y + h / 2)

def overlaps(a, b):
    return not (a[2] < b[0] or b[2] < a[0] or a[3] < b[1] or b[3] < a[1])

out = {}
for shape, acts in R.items():
    out[shape] = {}
    for act, cfg in acts.items():
        key = f'{shape}_{act}'
        days = []; km = 0; up = 0; dayrows = []
        for i, f in enumerate(cfg['files']):
            c, L, A = props(f)
            days.append(c); km += L; up += A
            if 'days' in cfg:
                t, s = cfg['days'][i]
                dayrows.append({'t': t, 's': s, 'm': f'{L / 1000:.1f} km · +{fmt(A)} m'})
        v, labels, zd = render(key, days, 'out')
        allc = [c for d in days for c in d]
        loop = hav(allc[0], allc[-1]) < 150
        # route path in hero pt
        d = ''
        for day in days:
            pts = dp([v.ll(lon, lat) for lon, lat, *_ in day], 0.35)
            d += 'M' + 'L'.join(f'{x:.1f} {y:.1f}' for x, y in pts)
        marks = []
        s = v.ll(*allc[0][:2])
        marks.append({'x': round(s[0], 1), 'y': round(s[1], 1), 'k': 'sf' if loop else 'start', 't': 'Start/Finish' if loop else 'Start'})
        if not loop:
            e = v.ll(*allc[-1][:2]); marks.append({'x': round(e[0], 1), 'y': round(e[1], 1), 'k': 'finish', 't': 'Finish'})
        for i, name in enumerate(cfg.get('stays', [])):
            p = v.ll(*days[i][-1][:2]); marks.append({'x': round(p[0], 1), 'y': round(p[1], 1), 'k': 'stay', 't': name})
        # label placement: marker boxes first
        taken = []
        for m in marks:
            taken.append((m['x'] - 16, m['y'] - 36, m['x'] + 16, m['y'] + 2))
            taken.append(text_box(m['x'], m['y'] + 11, m['t'], 11, 'm'))
        keep = []
        for l in labels:
            if l['y'] < 104 or l['y'] > 372 or l['x'] < 24 or l['x'] > HW - 24: continue
            size = {'town': 13, 'vil': 11.5, 'peak': 10.5, 'water': 11}[l['k']]
            if any(l['t'] == q['t'] for q in keep): continue
            b = text_box(l['x'], l['y'], l['t'], size, l['k'])
            if b[0] < 6 or b[2] > HW - 6: continue
            if any(overlaps(b, t) for t in taken): continue
            if l['k'] == 'peak' and sum(q['k'] == 'peak' for q in keep) >= 3: continue
            taken.append(b); keep.append({'x': round(l['x'], 1), 'y': round(l['y'], 1), 't': l['t'], 'k': l['k'], **({'e': fmt(l['e'])} if 'e' in l else {})})
            if len(keep) >= 6: break
        cap, prof = landmarks(allc)
        img = base64.b64encode(open(f'out/{key}.jpg', 'rb').read()).decode()
        out[shape][act] = {
            'name': cfg['name'], 'place': cfg['place'], 'loop': loop,
            'km': f'{km / 1000:.1f} km', 'time': dur(hours(act, km / 1000, up)), 'up': f'{fmt(up)} m',
            'img': 'data:image/jpeg;base64,' + img, 'path': d, 'marks': marks, 'labels': keep,
            'prof': prof, 'cap': cap, 'days': dayrows,
        }
        print(key, out[shape][act]['km'], out[shape][act]['time'], out[shape][act]['up'], 'labels', [k['t'] for k in keep], len(img) // 1024, 'KB')
json.dump(out, open('routes_data.json', 'w'), separators=(',', ':'), ensure_ascii=False)
print('total', os.path.getsize('routes_data.json') // 1024, 'KB')
