"""Take the drawn app parts (Buddy looks, landscapes, icons) out of the planning design file.
python tools/make_kit.py <mockups.html>  ->  assets/kit.json"""
import json, os, re, sys
h = open(sys.argv[1]).read(); ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
a = h.index('<svg width="0" height="0"'); b = h.index('<template id="t-start"'); head = h[a:b]
head = head[:head.rindex('</svg>') + 6]; head = re.sub(r'<image[^>]*id="base"[^>]*/>', '', head)
i = h.index('<template id="t-load"'); load = h[i:h.index('</template>', i)]
lay = re.findall(r'<div class="ly (\w)" style="top:(\d+)px"><svg[^>]*>(.*?)</svg></div>', load, re.S)
i = h.index('<template id="t-ready"'); items = re.findall(r'<svg class="it"[^>]*>(.*?)</svg>', h[i:h.index('</template>', i)], re.S)
i = h.index('const D='); D, _ = json.JSONDecoder().raw_decode(h[i + 8:])
json.dump(dict(defs=head, layers={k: [int(t), s] for k, t, s in lay}, items=items, stat=D['stat'], ic=D['ic']), open(os.path.join(ROOT, 'assets', 'kit.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
print(len(head), [k for k, *_ in lay], len(items), re.findall(r'<g id="([^"]+)"', head))

# The same landscapes, continued to both sides so they can fill a 16:9 frame. The middle 402 points match the app.
import random
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(sys.argv[1]))); import landscapes as L
def wide(kind, g=500, seed=4):
    c = L.P[kind]; r = random.Random(seed); r2 = random.Random(21); o = []; k = 'w' + kind; X0, X1 = -460, 862
    stops = lambda i, *q: f'<linearGradient id="{k}-{i}" x1="0" y1="0" x2="0" y2="1">' + ''.join(f'<stop offset="{a}" stop-color="{b}" stop-opacity="{z}"/>' for a, b, z in q) + '</linearGradient>'
    o.append('<defs>' + stops('s', (0, c['sky'][0], 1), (1, c['sky'][1], 1)) + stops('n', (0, c['near'][0], 1), (.55, c['near'][1], 1), (1, c['fg'], 1)) + stops('p', (.12, c['path'], 1), (.6, c['path'], 0)) + '</defs>')
    o.append(f'<rect x="{X0}" width="{X1 - X0}" height="{g}" fill="url(#{k}-s)"/>')
    if c['sun']:
        sx, sy = (62, g - 262) if kind == 'morning' else (208, g - 168); o += [f'<circle cx="{sx}" cy="{sy}" r="{R}" fill="{c["sun"]}" opacity="{a}"/>' for R, a in ((78, .16), (54, .28), (34, 1))]
    o += [L.cloud(262, 184, 1.05, .9), L.cloud(118, 64, .62, .7), L.cloud(-30, 170, .8, .6), L.cloud(560, 120, 1.2, .85), L.cloud(700, 220, .8, .7), L.cloud(-260, 96, 1.1, .8), L.cloud(-390, 210, .8, .6)]
    b = g - 66
    for x, d, s, t, f in ((-400, 0, 1.05, 'far', 1), (-150, 0, 1.0, 'far', 1), (-290, 0, 1.3, 'far', 0), (560, 0, 1.24, 'far', 0), (690, 0, .95, 'far', 1), (820, 0, 1.15, 'far', 0), (330, 0, 1.02, 'far', 1), (66, 0, 1.18, 'far', 0), (196, 4, .86, 'mid', 0), (-14, 6, .84, 'mid', 1), (404, 6, .9, 'mid', 0), (-210, 6, .92, 'mid', 0), (-430, 6, .8, 'mid', 1), (626, 6, .84, 'mid', 1), (776, 6, .8, 'mid', 0)):
        o.append(L.mount(x, b + d, s, *c[t], flip=bool(f)))
    h1 = [(X0, g - 100), (-300, g - 80), (-150, g - 112), (-10, g - 84), (90, g - 112), (210, g - 78), (320, g - 108), (412, g - 88), (540, g - 114), (690, g - 82), (X1, g - 106)]; o.append(L.hill(h1, c['r1'], g + 60))
    for x in list(range(2, 128, 15)) + list(range(268, 404, 15)): x += r.randint(-4, 4); o.append(L.tree(x, L.yat(h1, x) + 6, r.randint(30, 46), *c['t1']))
    for x in list(range(X0 + 8, -10, 16)) + list(range(418, X1 - 4, 16)):
        if r2.random() < .84: x += r2.randint(-4, 4); o.append(L.tree(x, L.yat(h1, x) + 6, r2.randint(30, 48), *c['t1']))
    h2 = [(X0, g - 50), (-280, g - 66), (-130, g - 42), (-10, g - 62), (70, g - 44), (200, g - 58), (330, g - 38), (412, g - 66), (560, g - 42), (700, g - 64), (X1, g - 46)]; o.append(L.hill(h2, c['r2'], g + 80))
    o.append(f'<path d="M150 {g-54}C186 {g-46} 176 {g-36} 132 {g-28} 84 {g-20} 40 {g-14}-10 {g-14}-90 {g-14} -130 {g-22} -190 {g-22}V{g+18}H-10C60 {g+16} 140 {g-6} 186 {g-22} 222 {g-34} 214 {g-50} 172 {g-56}Z" fill="{c["river"][0]}"/>')
    for x, y, h in ((-420, 2, 96), (-392, 12, 70), (-250, 0, 88), (-226, 10, 112), (-198, 4, 66), (-84, 8, 74), (470, 4, 74), (498, 12, 100), (628, 0, 84), (656, 10, 110), (684, 4, 66), (800, 6, 92), (832, 14, 116), (14, 0, 82), (40, 8, 62), (362, -2, 88), (392, 10, 104), (336, 6, 60)): o.append(L.tree(x, g - 40 + y, h, *c['t2']))
    h3 = [(X0, g - 4), (-300, g - 22), (-130, g - 6), (-10, g - 12), (110, g - 24), (201, g - 34), (300, g - 22), (412, g - 14), (560, g - 26), (720, g - 8), (X1, g - 18)]; o.append(L.hill(h3, f'url(#{k}-n)'))
    o.append(f'<path d="M232 {g-30}C262 {g-18} 300 {g} 268 {g+34} 232 {g+72} 130 {g+92} 96 {g+190} 74 {g+260} 96 {g+330} 130 {g+390}H330C250 {g+330} 214 {g+250} 250 {g+176} 290 {g+104} 366 {g+62} 336 {g+8} 318 {g-16} 276 {g-26} 246 {g-31}Z" fill="url(#{k}-p)"/>')
    for x, y in ((22, 14), (108, 8), (388, 12), (-60, 26), (-180, 10), (-330, 20), (470, 22), (590, 8), (760, 24)): o.append(f'<path d="M{x} {g+y}q-3-8-7-11m7 11q0-9 1-14m-1 14q3-7 8-10" fill="none" stroke="{c["t2"][0]}" stroke-width="3" stroke-linecap="round"/>')
    if kind != 'rain':
        for x, y, q in ((44, 14, '#fff'), (70, 6, '#ffd66b'), (374, 10, '#ffd66b'), (-110, 16, '#fff'), (-240, 24, '#ffd66b'), (520, 14, '#fff'), (660, 22, '#ffd66b')): o.append(f'<g transform="translate({x} {g+y})"><circle r="4.2" fill="{q}"/><circle r="1.7" fill="{"#f0a13c" if q == "#fff" else "#c0643c"}"/></g>')
    return ''.join(o)
p = os.path.join(ROOT, 'assets', 'kit.json'); K = json.load(open(p)); K['wide'] = {k: wide(k) for k in ('morning', 'gold', 'rain')}; K['art'] = L.items()
json.dump(K, open(p, 'w'), ensure_ascii=False, separators=(',', ':')); print({k: len(v) for k, v in K['wide'].items()}, list(K['art']))
