"""Writes the figure for the app: TrailMind/Theme/Buddy/BuddyArt.json. Usage: python3 export_app.py

The app stacks the same parts as build.py, so colour, outfit, headwear, companion and pose combine
freely. Every shape becomes one flat entry [path, fill, stroke, width, dash, opacity] with absolute
M/L/C/Q/Z commands and all group transforms already applied. The three meadow colours are written
as "body", "flank" and "cheek", so the app can dye them.
"""
import json, math, pathlib, re
import xml.etree.ElementTree as ET
import figure
from build import *
from wardrobe import *

figure.ANIMATED = True
SHARE = {COLORS["meadow"][0]: "body", COLORS["meadow"][1]: "flank", COLORS["meadow"][2]: "cheek"}

def mul(a, b):
    return (a[0]*b[0]+a[2]*b[1], a[1]*b[0]+a[3]*b[1], a[0]*b[2]+a[2]*b[3], a[1]*b[2]+a[3]*b[3], a[0]*b[4]+a[2]*b[5]+a[4], a[1]*b[4]+a[3]*b[5]+a[5])
def matrix(t):
    m = (1, 0, 0, 1, 0, 0)
    for name, args in re.findall(r"(\w+)\(([^)]*)\)", t or ""):
        v = [float(x) for x in re.split(r"[ ,]+", args.strip())]
        if name == "translate": m = mul(m, (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0))
        elif name == "scale": m = mul(m, (v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0))
        elif name == "rotate":
            a = math.radians(v[0]); c, s = math.cos(a), math.sin(a); r = (c, s, -s, c, 0, 0)
            if len(v) == 3: r = mul(mul((1, 0, 0, 1, v[1], v[2]), r), (1, 0, 0, 1, -v[1], -v[2]))
            m = mul(m, r)
        else: raise ValueError(name)
    return m
def outline(d):
    """SVG path data as absolute M/L/C/Q/Z segments."""
    tokens = re.findall(r"[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?", d); i = 0; out = []; x = y = sx = sy = 0.0; last = turn = None; cmd = None
    def take(n):
        nonlocal i
        v = [float(t) for t in tokens[i:i + n]]; i += n; return v
    while i < len(tokens):
        if tokens[i].isalpha(): cmd = tokens[i]; i += 1
        rel, c = cmd.islower(), cmd.upper(); ox, oy = (x, y) if rel else (0, 0)
        if c == "Z": out.append(("Z",)); x, y = sx, sy
        elif c == "M": a, b = take(2); x, y = ox + a, oy + b; sx, sy = x, y; out.append(("M", x, y)); cmd = "l" if rel else "L"
        elif c == "L": a, b = take(2); x, y = ox + a, oy + b; out.append(("L", x, y))
        elif c == "H": a, = take(1); x = ox + a; out.append(("L", x, y))
        elif c == "V": a, = take(1); y = oy + a; out.append(("L", x, y))
        elif c in "CS":
            if c == "S":
                p1 = (2 * x - last[0], 2 * y - last[1]) if last else (x, y); v = take(4)
            else: v = take(6); p1 = (ox + v[0], oy + v[1]); v = v[2:]
            p2 = (ox + v[0], oy + v[1]); x, y = ox + v[2], oy + v[3]
            out.append(("C", *p1, *p2, x, y)); last = p2; turn = None; continue
        elif c in "QT":
            if c == "T": q = (2 * x - turn[0], 2 * y - turn[1]) if turn else (x, y); v = take(2)
            else: v = take(4); q = (ox + v[0], oy + v[1]); v = v[2:]
            x, y = ox + v[0], oy + v[1]; out.append(("Q", *q, x, y)); turn = q; last = None; continue
        else: raise ValueError(cmd)
        last = turn = None
    return out
def oval(cx, cy, rx, ry):
    k = .5522847498
    return [("M", cx + rx, cy), ("C", cx + rx, cy + k*ry, cx + k*rx, cy + ry, cx, cy + ry), ("C", cx - k*rx, cy + ry, cx - rx, cy + k*ry, cx - rx, cy),
            ("C", cx - rx, cy - k*ry, cx - k*rx, cy - ry, cx, cy - ry), ("C", cx + k*rx, cy - ry, cx + rx, cy - k*ry, cx + rx, cy), ("Z",)]
def num(v): return f"{v:.2f}".rstrip("0").rstrip(".") or "0"
def shapes(svg, base=(1, 0, 0, 1, 0, 0)):
    """name -> flat shapes; a named group collects its shapes under its own name."""
    found = {}
    def walk(node, m, name):
        tag = node.tag
        if tag == "g":
            m = mul(m, matrix(node.get("transform"))); name = node.get("class", name)
            for child in node: walk(child, m, name)
            return
        f = lambda k: float(node.get(k))
        seg = (outline(node.get("d")) if tag == "path" else oval(f("cx"), f("cy"), f("rx"), f("ry")) if tag == "ellipse" else oval(f("cx"), f("cy"), f("r"), f("r")))
        point = lambda a, b: (m[0]*a + m[2]*b + m[4], m[1]*a + m[3]*b + m[5])
        d = "".join(s[0] + " ".join(num(v) for i in range(1, len(s), 2) for v in point(s[i], s[i + 1])) for s in seg)
        color = lambda c: None if c in (None, "none") else SHARE.get(c.lower(), {"#fff": "#ffffff", "#000": "#000000"}.get(c.lower(), c.lower()))
        size = math.sqrt(abs(m[0]*m[3] - m[1]*m[2]))
        dash = [round(float(v) * size, 2) for v in node.get("stroke-dasharray", "").split()] or None
        op = [d, color(node.get("fill")), color(node.get("stroke")), round(float(node.get("stroke-width", 0)) * size, 2), dash, float(node.get("fill-opacity", 1))]
        while len(op) > 2 and op[-1] in (None, 0, 1.0): op.pop()
        found.setdefault(name, []).append(op)
    for child in ET.fromstring(f"<svg>{svg}</svg>"): walk(child, base, "main")
    return found
def one(svg): return shapes(svg).get("main", [])

def pose(name):
    o = POSES[name]; back = shapes("".join(o["back"]()))
    return {"stand": [round(v, 5) for v in matrix(f'translate(0 {o.get("dy", -7)}) rotate({o.get("rot", 0)} 100 176)')], "face": o.get("face", "happy"),
            "shadow": back["main"][:1], "back": back["main"][1:], "parts": {k: v for k, v in back.items() if k != "main"}, "front": one("".join(o["front"]())),
            "friends": {k: one(companion(k, *o["spot"])) for k in COMPANIONS}}
def visage(kind):
    parts = shapes(face(kind)); return {"face": parts["main"], "eyes": parts.get("eyes", [])}
data = {"box": [-8, -12, 214, 224.7], "portrait": {"plain": [16, 6, 168, 176.4], "hat": [7, -9, 184, 193.2]}, "colors": {k: list(v) for k, v in COLORS.items()},
        "body": one(body()), "faces": {k: visage(k) for k in ("happy", "joy", "oops")}, "poses": {k: pose(k) for k in POSES},
        "heads": {k: one(f()) for k, f in HEADS.items()}, "outfits": {k: one(f()) for k, f in OUTFITS.items()}, "looks": {k: list(v) for k, v in LOOKS.items()}}
target = pathlib.Path(__file__).resolve().parents[3] / "TrailMind/Theme/Buddy/BuddyArt.json"
target.write_text(json.dumps(data, separators=(",", ":")) + "\n")
print(target.name, target.stat().st_size)
