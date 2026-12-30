"""Landscapes and item drawings of the planning screens. Usage: python3 landscapes.py

Writes the image sets wf.scene.*, wf.walk.*, wf.cloud and wf.item.* into the asset catalog, each
with a light and a dark file. Scenes are 402 x 874 with the ground line at 500, where Buddy stands.
"""
import json, pathlib, random, re, sys
sys.dont_write_bytecode = True
ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "docs/design/mascot"))
import figure as F
INK = "#1f2b25"
def mount(x, base, s, c, shade, snow, flip=False):
    segs = F.SEGS; left, right = F.cut(segs[2], F.at_y(segs[2], 60))[1], F.cut(segs[5], F.at_y(segs[5], 67))[0]
    cap = F.line([left, segs[3], segs[4], right]) + f"C138 76 127.5 76 124.5 66.5 121 79 104.5 80.5 100.5 67.5 95.5 76 83 75.5 79.5 65.5 74 71.5 63 69.5 {F.n(left[0][0])} {F.n(left[0][1])}Z"
    fl = F.cut(segs[5], F.at_y(segs[5], 60))[1]
    sh = F.line([fl, segs[6], segs[7]]) + f"C120 176 118 150 126 120 130 100 126 80 {F.n(fl[0][0])} {F.n(fl[0][1])}Z"
    f = -1 if flip else 1
    return f'<g transform="translate({x} {base}) scale({s*f:.3f} {s:.3f}) translate(-100 -172)"><path d="{F.BODY}" fill="{c}"/><path d="{sh}" fill="{shade}"/><path d="{cap}" fill="{snow}"/></g>'
def tree(x, y, h, c, d):
    s = h / 100
    return (f'<g transform="translate({x:.0f} {y:.0f}) scale({s:.2f})"><rect x="-5" y="-8" width="10" height="16" rx="3" fill="#7a553b"/>'
            f'<path d="M0-92 17-60H-17ZM0-72 24-34H-24ZM0-48 30-8H-30Z" fill="{c}" stroke="{c}" stroke-width="9" stroke-linejoin="round"/>'
            f'<path d="M3-90 17-60H7ZM6-60 24-34H10ZM8-34 30-8H12Z" fill="{d}" stroke="{d}" stroke-width="7" stroke-linejoin="round"/></g>')
def hill(pts, c, bottom=880):
    d = f"M{pts[0][0]} {pts[0][1]}"
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        m = (x0 + x1) / 2; d += f"C{m} {y0} {m} {y1} {x1} {y1}"
    return f'<path d="{d}V{bottom}H{pts[0][0]}Z" fill="{c}"/>'
def yat(pts, x):
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x0 <= x <= x1:
            t = (x - x0) / (x1 - x0)
            for _ in range(12):  # x is a cubic in t with both handles in the middle
                f = 1.5*t*(1-t)**2 + 1.5*t*t*(1-t) + t**3 - (x - x0) / (x1 - x0); t = min(1, max(0, t - f / 1.2))
            return y0 + (y1 - y0) * (3*t*t - 2*t**3)
    return pts[-1][1]
def cloud(x, y, s, o=.95): return f'<path transform="translate({x} {y}) scale({s})" opacity="{o}" d="M14 40a14 14 0 0 1-1-28A20 20 0 0 1 50 6a15 15 0 0 1 24 10 12.500 12.500 0 0 1 2 24Z" fill="#fff"/>'
P = {
 "morning": dict(sky=("#9fdcf3", "#e8f8ee"), sun="#ffd95f", far=("#bfe5dc", "#aedbd1", "#fff"), mid=("#93d1ab", "#82c49c", "#fbfffc"), r1="#76bf86", t1=("#57a56e", "#4b9762"), r2="#5aa968", t2=("#3d8a57", "#337b4c"), near=("#66b56b", "#3f8d58"), path="#f6e3b8", river=("#8fd3ec", "#c5ebf7"), fg="#2c7350"),
 "gold": dict(sky=("#ffc58f", "#fff0cf"), sun="#fff3c4", far=("#e9b7a4", "#dfa793", "#fff6ea"), mid=("#bcc08f", "#adb380", "#fff9ec"), r1="#93b978", t1=("#6f9f66", "#62915a"), r2="#73a963", t2=("#4a8a55", "#3e7b4a"), near=("#7dba66", "#4c9258"), path="#fbe6b6", river=("#f5cfa0", "#ffe9c4"), fg="#2f7350"),
 "morning-dark": dict(sky=("#0f2a3c", "#2f6264"), sun="#f3efd2", far=("#2a5660", "#234b55", "#b9d3d6"), mid=("#24594c", "#1e4d42", "#c3dcd6"), r1="#205645", t1=("#1a493a", "#153e31"), r2="#1b4c3a", t2=("#123828", "#0e2e21"), near=("#1f5c40", "#123f2c"), path="#a99a70", river=("#3b7d92", "#6fb0bf"), fg="#0d2a1e"),
 "gold-dark": dict(sky=("#35294a", "#b56f5e"), sun="#ffd9a0", far=("#74506a", "#67465e", "#e6cfd0"), mid=("#52604e", "#475443", "#dcd9c6"), r1="#375b42", t1=("#2a4d38", "#234230"), r2="#2a523b", t2=("#1c3d2b", "#163323"), near=("#2c5e40", "#16412c"), path="#b0946c", river=("#8f6e73", "#cc9f92"), fg="#0f2d20"),
 "rain-dark": dict(sky=("#1b2d38", "#40606a"), sun=None, far=("#36545e", "#2e4a54", "#9fb6ba"), mid=("#2c534d", "#264843", "#a8bfbc"), r1="#244d3f", t1=("#1b4033", "#16362a"), r2="#1d4737", t2=("#14352b", "#102c22"), near=("#225342", "#153c2e"), path="#87805f", river=("#3d6a7a", "#5d8b99"), fg="#0e271c"),
 "rain": dict(sky=("#86a9ba", "#cfe0e2"), sun=None, far=("#a9c4c8", "#9cb9be", "#eef5f5"), mid=("#86b4a4", "#79a898", "#eaf3f1"), r1="#6ba387", t1=("#4f8a70", "#457d64"), r2="#559372", t2=("#397458", "#30674d"), near=("#5aa070", "#38795a"), path="#d8cda8", river=("#86b9cc", "#aed3de"), fg="#255f47"),
}
def scene(name, ground=500, seed=4):
    c = P[name]; kind, _, dark = name.partition("-"); r = random.Random(seed); g = ground; k = kind; o = []
    o.append(f'<defs><linearGradient id="{k}-s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{c["sky"][0]}"/><stop offset="1" stop-color="{c["sky"][1]}"/></linearGradient><linearGradient id="{k}-n" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{c["near"][0]}"/><stop offset=".55" stop-color="{c["near"][1]}"/><stop offset="1" stop-color="{c["fg"]}"/></linearGradient><linearGradient id="{k}-p" x1="0" y1="0" x2="0" y2="1"><stop offset=".12" stop-color="{c["path"]}"/><stop offset=".6" stop-color="{c["path"]}" stop-opacity="0"/></linearGradient></defs>')
    o.append(f'<rect width="402" height="{g}" fill="url(#{k}-s)"/>')
    if c["sun"]:
        sx, sy = (62, g - 262) if kind == "morning" else (208, g - 168)
        if dark:
            o += [f'<circle cx="{r.randint(6, 396)}" cy="{r.randint(20, g - 300)}" r="{r.choice((.9, 1.2, 1.6))}" fill="#ffffff" opacity="{r.choice((.45, .65, .85))}"/>' for _ in range(46)]
        r = random.Random(seed)
        o += [f'<circle cx="{sx}" cy="{sy}" r="{R}" fill="{c["sun"]}" opacity="{a}"/>' for R, a in ((78, .16), (54, .28), (34, 1))]
    b = g - 66
    o += [mount(330, b, 1.02, *c["far"], flip=True), mount(66, b, 1.18, *c["far"]), mount(196, b + 4, .86, *c["mid"]), mount(-14, b + 6, .84, *c["mid"], flip=True), mount(404, b + 6, .9, *c["mid"])]
    h1 = [(-10, g - 84), (90, g - 112), (210, g - 78), (320, g - 108), (412, g - 88)]; o.append(hill(h1, c["r1"], g + 60))
    for x in list(range(2, 128, 15)) + list(range(268, 404, 15)): x += r.randint(-4, 4); o.append(tree(x, yat(h1, x) + 6, r.randint(30, 46), *c["t1"]))
    h2 = [(-10, g - 62), (70, g - 44), (200, g - 58), (330, g - 38), (412, g - 66)]; o.append(hill(h2, c["r2"], g + 80))
    o.append(f'<path d="M150 {g-54}C186 {g-46} 176 {g-36} 132 {g-28} 84 {g-20} 40 {g-14}-10 {g-14}V{g+18}C60 {g+16} 140 {g-6} 186 {g-22} 222 {g-34} 214 {g-50} 172 {g-56}Z" fill="{c["river"][0]}"/><path d="M160 {g-51}C194 {g-43} 176 {g-32} 134 {g-22} 90 {g-12} 40 {g-4}-10 {g-3}" fill="none" stroke="{c["river"][1]}" stroke-width="3" stroke-linecap="round"/>')
    for x, y, h in ((14, 0, 82), (40, 8, 62), (362, -2, 88), (392, 10, 104), (336, 6, 60)): o.append(tree(x, g - 40 + y, h, *c["t2"]))
    h3 = [(-10, g - 12), (110, g - 24), (201, g - 34), (300, g - 22), (412, g - 14)]; o.append(hill(h3, f"url(#{k}-n)"))
    o.append(f'<path d="M232 {g-30}C262 {g-18} 300 {g} 268 {g+34} 232 {g+72} 130 {g+92} 96 {g+190} 74 {g+260} 96 {g+330} 130 {g+390}H330C250 {g+330} 214 {g+250} 250 {g+176} 290 {g+104} 366 {g+62} 336 {g+8} 318 {g-16} 276 {g-26} 246 {g-31}Z" fill="url(#{k}-p)"/>')
    for x, y in ((22, 14), (108, 8), (388, 12)): o.append(f'<path d="M{x} {g+y}q-3-8-7-11m7 11q0-9 1-14m-1 14q3-7 8-10" fill="none" stroke="{c["t2"][0]}" stroke-width="3" stroke-linecap="round"/>')
    if kind != "rain":
        for x, y, q in ((44, 14, "#fff"), (70, 6, "#ffd66b"), (374, 10, "#ffd66b")): o.append(f'<g transform="translate({x} {g+y})"><circle r="4.200" fill="{q}"/><circle r="1.700" fill="{"#f0a13c" if q == "#fff" else "#c0643c"}"/></g>')
    return "".join(o)
def strip(palette="morning", seed=7, w=804):
    """A landscape that repeats every w points, for the walking screen."""
    r = random.Random(seed); c = P[palette]
    far = "".join(mount(x + d, 250, s, *c["far"], flip=f) for d in (-w, 0, w) for x, s, f in ((90, 1.1, 0), (300, .85, 1), (520, 1.2, 0), (730, .9, 1)))
    pts = [(0, 236), (130, 214), (290, 244), (450, 218), (620, 246), (804, 236)]
    xs = [(x, r.randint(38, 66)) for x in range(20, w, 34)]
    mid = hill(pts, c["r1"], 420) + "".join(tree(x + d, yat(pts, x) + 8, h, *c["t1"]) for d in (-w, 0, w) for x, h in xs)
    xs = [(x + r.randint(-20, 20), r.randint(86, 130)) for x in range(50, w, 134)]
    near = "".join(tree(x + d, 296, h, *c["t2"]) for d in (-w, 0, w) for x, h in xs)
    return far, mid, near
S = lambda d, f="none", w=2.6, s=INK: f'<path d="{d}" fill="{f}" stroke="{s}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
def items():
    t = lambda x, y, k: f'<g transform="translate({x} {y}) scale({k})">' + S("M0-20 10-4H-10Z", "#5aa968", 2.6 / k) + S("M0-9 13 9H-13Z", "#5aa968", 2.6 / k) + S("M0 9V15", "none", 2.6 / k) + "</g>"
    return {
     "wood": t(31, 27, .82) + t(17, 27, 1.08),
     "water": S("M24 5C31 14 36.500 20 36.500 27.500A12.500 12.500 0 0 1 11.500 27.500C11.500 20 17 14 24 5Z", "#8fd3ec") + S("M18 28a6.500 6.500 0 0 0 5 6", "none", 2.6, "#fff") ,
     "view": '<circle cx="34" cy="13" r="5.500" fill="#ffd66b" stroke="#1f2b25" stroke-width="2.600"/>' + S("M4 39 18 14C19.500 11.500 21.500 11.500 23 14L37 39Z", "#7dbb6a") + S("M13.500 22 18 14C19.500 11.500 21.500 11.500 23 14L27.500 22 24 24.500 20.500 21.500 17 24.500Z", "#fff") + S("M29 39 36 27 44 39Z", "#5aa968"),
     "quiet": '<g transform="translate(25 25) scale(1.150)">' + F.bird(0, 0, 1) + "</g>",
     "coat": S("M17 9 7 16 9 27 14 25V40H34V25L39 27 41 16 31 9Z", "#ffd66b") + S("M17 9C18 15 30 15 31 9 28 6 20 6 17 9Z", "#f0b548") + S("M24 14V40M18.500 31H21M27 31H29.500"),
     "bottle": S("M17 16C17 13 19 12.500 19 10H29C29 12.500 31 13 31 16V39C31 42 17 42 17 39Z", "#8fd3ec") + S("M19 10V5H29V10Z", "#fff") + S("M17 23H31V32H17Z", "#fff"),
     "boot": '<g transform="translate(17.5 33) scale(1.08)">' + re.sub(r"^<g[^>]*>|</g>$", "", F.boot(0, 0)) + "</g>",
     "aid": S("M18 14V10H30V14") + S("M7 18C7 15 8 14 11 14H37C40 14 41 15 41 18V36C41 39 40 40 37 40H11C8 40 7 39 7 36Z", "#e0703f") + S("M22 20H26V25H31V29H26V34H22V29H17V25H22Z", "#fff", 2),
     "pot": S("M10 20H35V34C35 38 33 40 29 40H16C12 40 10 38 10 34Z", "#aebab3") + S("M35 23C43 21 43 33 35 32M8 20H37M22 20V16") + S("M17 11C15 8 19 7 17 4M27 11C25 8 29 7 27 4", "none", 2.4, "#7e8f89"),
     "sun": S("M20 21C22 19.5 26 19.5 28 21") + "".join(S(f"M{x} 21C{x} 18 {x+2} 17 {x+5} 17H{x+11}C{x+14} 17 {x+16} 18 {x+16} 21 {x+16} 28 {x+13} 32 {x+8} 32S{x} 28 {x} 21Z", "#f0a13c") + S(f"M{x+4} 21.5l3-1", "none", 2, "#fff") for x in (4, 28)),
     "food": S("M24 16C20 12 9 12 9 25 9 35 16 42 20 42 22 42 23 41 24 41S26 42 28 42C32 42 39 35 39 25 39 12 28 12 24 16Z", "#e0703f") + S("M24 15C24 10 28 6 33 6 33 11 29 14.5 24 15Z", "#7dbb6a") + S("M15 24C15 21 16.500 19.500 18.500 19", "none", 2.4, "#fff"),
     "light": S("M5 19H20L28 13V35L20 29H5C4 29 3 28 3 27V21C3 20 4 19 5 19Z", "#aebab3") + S("M28 13V35", "#ffd66b") + S("M10 24H14", "none", 3, "#e0703f") + S("M34 17l7-4M35.500 24H44M34 31l7 4", "none", 3, "#f0b548"),
     "tent": S("M24 9V4.500") + S("M24 9 44 40H4Z", "#e0703f") + S("M24 20 33 40H15Z", "#f4f1e6"),
     "map": S("M5 13 17 8V36L5 41Z", "#a6d3bd") + S("M17 8 31 13V41L17 36Z", "#f4f1e6") + S("M31 13 43 8V36L31 41Z", "#a6d3bd") + S("M11 30C16 24 22 32 26 25S34 20 38 17", "none", 2.6, "#d9673a"),
     "power": S("M14 9C14 7 15 6 17 6H31C33 6 34 7 34 9V39C34 41 33 42 31 42H17C15 42 14 41 14 39Z", "#bb9fd3") + S("M26 14 20 25H25L22 34 29 22H24Z", "#ffd66b", 2),
    }

def svg(body, w, h): return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{body}</svg>\n'
def save(name, light, dark):
    folder = ROOT / f"TrailMind/Assets.xcassets/Wanderful/wf.{name}.imageset"; folder.mkdir(parents=True, exist_ok=True)
    stem = name.replace(".", "-"); (folder / f"{stem}.svg").write_text(light); (folder / f"{stem}-dark.svg").write_text(dark)
    look = [{"appearance": "luminosity", "value": "dark"}]
    (folder / "Contents.json").write_text(json.dumps({"images": [{"filename": f"{stem}.svg", "idiom": "universal"}, {"appearances": look, "filename": f"{stem}-dark.svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1}, "properties": {"preserves-vector-representation": True, "template-rendering-intent": "original"}}, indent=2) + "\n")
if __name__ == "__main__":
    for name in ("morning", "gold", "rain"): save(f"scene.{name}", svg(scene(name), 402, 874), svg(scene(name + "-dark"), 402, 874))
    for part, light, dark in zip(("far", "mid", "near"), strip(), strip("morning-dark")): save(f"walk.{part}", svg(light, 804, 300), svg(dark, 804, 300))
    puff = '<path d="M14 40a14 14 0 0 1-1-28A20 20 0 0 1 50 6a15 15 0 0 1 24 10 12.5 12.5 0 0 1 2 24Z" fill="{}"/>'
    puff = f'<g transform="translate(0 4)">{puff}</g>'; save("cloud", svg(puff.format("#ffffff"), 92, 46), svg(puff.format("#5f8791"), 92, 46))
    for name, art in items().items():
        art = art.replace("#1f2b25", INK); save(f"item.{name}", svg(art, 48, 48), svg(art.replace(INK, "#dfeae3"), 48, 48))
