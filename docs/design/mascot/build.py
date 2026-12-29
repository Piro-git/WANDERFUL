"""Builds the Wanderful mascot (Trail Buddy, second generation) as plain SVG.

Only paths, ellipses, rects, groups and transforms: no clip paths, filters or CSS,
so the asset catalog renders the files exactly like a browser does.
Usage: python3 build.py [output folder]
"""
import math, pathlib, sys

INK, GREEN, SHADE, LIGHT = "#1f2b25", "#7dbb6a", "#6aa95b", "#97cd84"
SNOW, SNOWSH = "#ffffff", "#d9eee6"
RUST, RUSTD = "#c0643c", "#a34f2c"
SAND, CREAM, WOOD, SUN, SUND = "#e9d3a6", "#f4f1e6", "#8a5a3b", "#ffd66b", "#f0b548"
BLUSH, TONGUE, MINT, FOREST = "#f3a488", "#ff8f86", "#a6d3bd", "#2f6e4c"
W = 3.2

def p(d, fill="none", stroke=INK, w=W, extra=""):
    s = f' stroke="{stroke}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
    return f'<path d="{d}" fill="{fill}"{s}{extra}/>'
def e(cx, cy, rx, ry, fill, stroke=None, w=W, extra=""):
    s = f' stroke="{stroke}" stroke-width="{w}"' if stroke else ""
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}"{s}{extra}/>'
ANIMATED = False
def part(name, *c): return f'<g class="{name}">' + "".join(c) + "</g>" if ANIMATED else "".join(c)
def g(t, *c): return f'<g transform="{t}">' + "".join(c) + "</g>"

# ---- body ---------------------------------------------------------------
# A soft mountain whose summit leans over a little, like a sleeping cap.
# Cubic segments, clockwise from the middle of the base.
SEGS = [((100,176),(70,176),(46,175),(36,166)), ((36,166),(24,154),(28,124),(40,95)),
        ((40,95),(51,68),(68,40),(91,20)), ((91,20),(98,13.5),(108,11.5),(114,16)),
        ((114,16),(119.5,20.5),(118.5,28),(122,37)), ((122,37),(128,52),(149,72),(159,96)),
        ((159,96),(171,125),(176,154),(164,166)), ((164,166),(154,175),(130,176),(100,176))]
def n(v): return f"{v:.2f}".rstrip("0").rstrip(".")
def cut(seg, t):
    """Split a cubic at t, so other shapes can follow the outline exactly."""
    mix = lambda u, v: tuple(a + (b - a) * t for a, b in zip(u, v))
    a, b, c, d = seg; ab, bc, cd = mix(a, b), mix(b, c), mix(c, d)
    abc, bcd = mix(ab, bc), mix(bc, cd); m = mix(abc, bcd)
    return (a, ab, abc, m), (m, bcd, cd, d)
def at_y(seg, y):
    lo, hi = 0.0, 1.0; up = seg[3][1] < seg[0][1]
    for _ in range(40):
        t = (lo + hi) / 2; v = cut(seg, t)[0][3][1]
        if (v > y) == up: lo = t
        else: hi = t
    return t
def line(segs, move=True):
    d = f"M{n(segs[0][0][0])} {n(segs[0][0][1])}" if move else ""
    return d + "".join("C" + " ".join(f"{n(x)} {n(y)}" for x, y in s[1:]) for s in segs)
BODY = line(SEGS) + "Z"
def body():
    flank = cut(SEGS[5], at_y(SEGS[5], 78))[1]
    x, y = flank[0]
    shade = line([flank, SEGS[6], SEGS[7]]) + f"C82 176 66 175.6 55 173.6 96 173 134 168 146 152 156 138 156 116 {n(x)} {n(y)}Z"
    return p(BODY, GREEN, None) + p(shade, SHADE, None) + p(BODY) + snow()
def snow():
    left, right = cut(SEGS[2], at_y(SEGS[2], 60))[1], cut(SEGS[5], at_y(SEGS[5], 67))[0]
    (lx, ly), (rx, ry) = left[0], right[3]
    d = line([left, SEGS[3], SEGS[4], right]) + (
        f"C138 76 127.5 76 124.5 66.5 121 79 104.5 80.5 100.5 67.5 95.5 76 83 75.5 79.5 65.5 74 71.5 63 69.5 {n(lx)} {n(ly)}Z")
    sh = line([SEGS[4], right]) + "C138 76 127.5 76 124.5 66.5 123.4 70.4 121 73.2 118 74.8 121 58 113 42 111 30 110.2 24.6 111.6 19.8 114 16Z"
    return p(d, SNOW, None) + p(sh, SNOWSH, None) + p(d)

# ---- face ---------------------------------------------------------------
def eye(x, y, look=(0, 0), rx=8.2, ry=10.6):
    lx, ly = look
    return (e(x, y, rx, ry, INK) + f'<circle cx="{x+2.6+lx}" cy="{y-4+ly}" r="3.5" fill="#fff"/>'
            + f'<circle cx="{x-2.6+lx}" cy="{y+4.4+ly}" r="1.6" fill="#fff"/>')
def face(kind="happy", look=(0, 0)):
    out = [e(59.5, 106.5, 8.6, 5.8, BLUSH), e(138.5, 106.5, 8.6, 5.8, BLUSH)]
    if kind == "joy":
        out += [p("M69 95q8-12 16 0", w=4.2), p("M113 95q8-12 16 0", w=4.2)]
    else:
        out += [part("eyes", eye(77, 93, look), eye(121, 93, look))]
    if kind in ("happy", "joy"):
        out += [p("M88 103Q99 106.6 110 103 109.6 117.4 99 117.4 88.4 117.4 88 103Z", INK, INK, 3),
                p("M92.2 112.6Q99 107.4 105.8 112.6 103.4 116.4 99 116.4 94.6 116.4 92.2 112.6Z", TONGUE, None)]
    elif kind == "oops":
        out += [p("M90 110q4.5-5 9 0t9 0", w=3.6)]
    if kind == "oops":
        out += [p("M144.4 80C149.4 86 151.4 89.4 151.4 92.6 151.4 96 148.4 98.4 145 98.4S138.8 96 138.8 92.6C138.8 89.4 140.4 86 144.4 80Z", "#d3efe5", w=2.6)]
    return "".join(out)

# ---- scarf --------------------------------------------------------------
def scarf(tails=True):
    # rolled neckerchief: slim at the shoulders, meeting in a woggle, tails on the belly
    t = [p("M95 144C88 150 83.5 156 81 165.5 87 164 92 165 96.5 169 100.5 162 101.5 154 101 145Z", RUST),
         p("M102 144C110 149 116.5 155 119.6 163.4 113.5 162.8 108.5 164.4 104.5 168.2 100.5 161 99.4 154 99.6 145Z", RUST)] if tails else []
    return "".join(t + [
        p("M35.4 105C53 119 73 130.5 95 136.5V147C69 142.5 45 131.5 28.6 117.6 29.6 112.6 32 108 35.4 105Z", RUST),
        p("M163.8 105C147 119 127 130.5 105 136.5V147C131 142.5 155 131.5 171.2 117.6 170 112.6 167.4 108 163.8 105Z", RUST),
        p("M43 119.4C57 129 71 135.6 86 140M156.4 119.4C143 129 129 135.6 114 140", stroke=RUSTD, w=2.4),
        *([p("M91.5 142.4C91.5 136.8 95 134 100.2 134S109 136.8 109 142.4 105.6 151 100.2 151 91.5 148 91.5 142.4Z", SAND)] if tails else []),
    ])

# ---- limbs --------------------------------------------------------------
def limb(d, w=13, fill=GREEN):
    return p(d, stroke=INK, w=w + 2 * W) + p(d, stroke=fill, w=w)
def boot(x, y, flip=False, rot=0):
    s = -1 if flip else 1
    return g(f"translate({x} {y}) scale({s} 1) rotate({rot})",
        p("M-9 -13H8.5C9 -9.5 10 -7.6 13 -6.6 19 -4.8 23 -1.5 23 5H-9.5Z", RUST),
        p("M-10 4.5H22.8C25.4 4.5 25.8 11 22 11H-8.5C-12.4 11 -12.6 4.5 -10 4.5Z", CREAM),
        p("M-10 -19.5H9.5C13 -19.5 13 -12.5 9.5 -12.5H-10C-13.4 -12.5 -13.4 -19.5 -10 -19.5Z", CREAM),
        p("M2.5 -7l4-1.4M5.5 -2l4.5-2", stroke=CREAM, w=2.3))
def palm(x, y, rot=0, thumb=1):
    """Open mitten with the wrist at the bottom, drawn over the end of an arm."""
    return g(f"translate({x} {y}) rotate({rot}) scale({thumb} 1)",
        p("M-8.1 13C-8.1 9.6 -11.8 6 -12.4 -0.6 -13.2 -9.6 -7.2 -15.4 0.2 -14.8 6.4 -14.2 9.4 -9.4 9.6 -3.4 11.6 -6.4 15.4 -6.8 17.2 -4 19.4 0 13.4 5.6 9.6 8 8.4 9 8.1 11 8.1 13", GREEN))
def fist(x, y, rot=0, s=1):
    """Closed mitten wrapped around a stick or an edge."""
    return g(f"translate({x} {y}) rotate({rot}) scale({s} 1)",
        p("M-10 1C-11 -6 -6.5 -10 0 -10S11 -6.5 11 0 7 10 0 10 -9.2 7 -10 1Z", GREEN),
        p("M10.4 -2.6H3.4M10.4 3.2H4", w=2.6))
def arm(p0, c1, c2, p3, thumb=1):
    """Arm with an open hand that continues in the direction the arm ends in."""
    dx, dy = p3[0] - c2[0], p3[1] - c2[1]; l = math.hypot(dx, dy); dx, dy = dx / l, dy / l
    d = f"M{n(p0[0])} {n(p0[1])}C{n(c1[0])} {n(c1[1])} {n(c2[0])} {n(c2[1])} {n(p3[0])} {n(p3[1])}"
    return limb(d) + palm(n(p3[0] + 12 * dx), n(p3[1] + 12 * dy), n(math.degrees(math.atan2(dx, -dy))), thumb)
def stick(x1, y1, x2, y2):
    return p(f"M{x1} {y1}L{x2} {y2}", stroke=INK, w=6 + 2 * 2.6) + p(f"M{x1} {y1}L{x2} {y2}", stroke=WOOD, w=6)
def bird(x, y, s=.86, flip=False, fly=False, rot=0):
    wing = (p("M0 -3C-1 -12 4 -20 11 -22 14 -15 13.6 -6 9 -0.5 6 1.6 1.6 0.6 0 -3Z", SUND, w=2.6) if fly
            else p("M1 0C4 -3 9 -2.4 11 0 9 5 3.6 5.6 1 0Z", SUND, w=2.2))
    return g(f"translate({x} {y}) scale({-s if flip else s} {s}) rotate({rot})",
        p("M8 3L18.5 -3 17.5 5.5Z", SUND, w=2.6),
        p("M-10 -5.6L-18.5 -1.6 -10.2 2.2Z", "#e8863f", w=2.4),
        p("M-11 0C-11 -8 -5 -12.5 1 -12.5 8 -12.5 12.5 -7 12.5 0 12.5 7 7 10.5 0 10.5S-11 7 -11 0Z", SUN, w=2.8),
        wing, f'<circle cx="-4.4" cy="-4.4" r="1.9" fill="{INK}"/>')
def shadow(cx=100, rx=62, cy=200): return e(cx, cy, rx, 7.5, "#000", extra=' fill-opacity="0.13"')

def svg(*c, box="0 0 200 210", size=(200, 210)):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size[0]}" height="{size[1]}" viewBox="{box}">\n'
            + "\n".join(c) + "\n</svg>\n")

# ---- poses --------------------------------------------------------------
BOX = "-8 -12 214 224.7"  # same 200:210 ratio as the current wf.mascot asset
def up(*c, rot=0, dx=0, dy=-7): return g(f"translate({dx} {dy}) rotate({rot} 100 176)", *c)

def wave():
    return svg(shadow(98, 66),
        limb("M78 164V182"), limb("M122 164V182"),
        boot(75, 189, True, -10), boot(123, 189),
        part("arm", arm((42, 143), (24, 139), (11, 122), (9.5, 103))),
        limb("M160 146C171 146 178 139 182 130"),
        part("top", up(body(), face(), scarf(), rot=-2.5)),
        stick(185, 60, 180, 197), part("bird", bird(185.5, 49, .86)),
        fist(182.4, 127, 2), box=BOX)

def fold_map():
    # three panels with the calculated route running across them
    return "".join([
        p("M52 124L82 133V176L52 167Z", MINT), p("M82 133L116 124V167L82 176Z", CREAM), p("M116 124L148 133V176L116 167Z", MINT),
        p("M52 156L62 143 70 152 76 146 82 154V176L52 167Z", FOREST, None),
        p("M52 124L82 133V176L52 167Z"), p("M82 133L116 124V167L82 176Z"), p("M116 124L148 133V176L116 167Z"),
        p("M90 162C98 166 106 160 104 152 102 144 112 140 120 146 128 152 126 160 136 156", stroke=RUST, w=3.4, extra=' stroke-dasharray="0.1 6"'),
        f'<circle cx="90" cy="162" r="3.6" fill="{SNOW}" stroke="{INK}" stroke-width="2.4"/>',
        p("M136 158C130 150 129.4 147.6 129.4 145.4 129.4 141.6 132.4 139 136 139S142.6 141.6 142.6 145.4C142.6 147.6 142 150 136 158Z", SUN, w=2.4)])
def plan():
    return svg(shadow(),
        limb("M78 164V182"), limb("M122 164V182"),
        boot(76, 189, True), boot(124, 189),
        up(body(), face(), scarf(False), rot=2.5),
        limb("M37 137C32 143 34 149 43 149"), limb("M163 137C169 143 167 151 158 152"),
        fold_map(), fist(49, 148, 180), fist(151, 153), bird(137, 115.5), box=BOX)

def walk():
    return svg(shadow(100, 64),
        limb("M84 162C78 170 72 174 66 180"), limb("M120 162C126 170 130 174 134 180"),
        boot(58, 186, False, 24), boot(136, 186, False, -16),
        arm((44, 138), (35, 150), (25, 150), (18, 138), -1),
        limb("M160 146C171 144 177 138 181 130"),
        up(body(), face(), scarf(), rot=5, dy=-8),
        stick(176, 60, 189, 196), fist(182.4, 127, -4), bird(22, 48, .86, True, True, -8), box=BOX)

def jump():
    return svg(shadow(100, 40, 204),
        limb("M80 158C78 168 72 172 66 176"), limb("M120 158C122 168 128 172 134 176"),
        boot(64, 184, True, -26), boot(136, 184, False, -26),
        arm((42, 138), (26, 131), (16, 112), (12, 92)),
        arm((158, 138), (174, 131), (184, 112), (188, 92), -1),
        up(body(), face("joy"), scarf(), dy=-12),
        bird(163, 28, .86, False, True, 8),
        p("M30 34l-5-9M46 24l-1-10M18 50l-9-4", stroke=SUN, w=4), box=BOX)

def oops():
    return svg(shadow(),
        limb("M78 164V182"), limb("M122 164V182"),
        boot(76, 189, True), boot(124, 189),
        limb("M44 128C24 132 16 146 34 152"),
        limb("M160 142C190 140 194 92 160 62"),
        up(body(), face("oops"), scarf(), rot=-4),
        fist(41, 152, 180), fist(153, 58, 215), bird(13, 192.5, .86, True), box=BOX)

def head():
    """Close-up without limbs, for round avatars and small sizes."""
    return svg(up(body(), face(), scarf(), rot=-2.5, dy=0), box="16 6 168 176.4")

POSES = {"buddy-wave": wave, "buddy-map": plan, "buddy-walk": walk,
         "buddy-jump": jump, "buddy-oops": oops, "buddy-head": head}

if __name__ == "__main__":
    out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "."); out.mkdir(parents=True, exist_ok=True)
    for name, f in POSES.items(): (out / f"{name}.svg").write_text(f())
