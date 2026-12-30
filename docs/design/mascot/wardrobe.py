"""Everything a user can pick for Trail Buddy: colours, headwear, outfits, companions, looks.

Headwear and outfits are drawn in the coordinates of the upright body (see figure.SEGS), so one
drawing fits every pose. Headwear leaves the snow fringe visible, like hair under a hat.
"""
import math
from figure import *

# name -> (body, flank, cheeks); swapped in last, so no item may use the three default values
COLORS = {
    "meadow": (GREEN, SHADE, BLUSH), "fir": ("#55a085", "#438c72", "#f0a892"), "glacier": ("#8fcde2", "#76b8cf", "#f4a79b"),
    "sunset": ("#f09a78", "#df8361", "#d9604a"), "heather": ("#bb9fd3", "#a689c1", "#f0959b"),
    "gorse": ("#f2c862", "#e0b24b", "#ee8f6a"), "granite": ("#aebab3", "#99a69f", "#eea08e"), "blossom": ("#efaac2", "#dd91ac", "#dd6f86"),
}

# ---- headwear -----------------------------------------------------------
def scout_hat():
    return "".join([
        p("M39 52C42 44 66 41 99 41S155 43 159 51C161 58 132 63 99 63S37 60 39 52Z", SAND),
        p("M50 54C64 58 82 59.6 99 59.6S136 58 149 53", stroke="#cfb482", w=2, extra=' stroke-dasharray="4 5"'),
        p("M69 49C70 32 79 10 89 4.6 94 2 97.6 6.4 101 6.6 104.6 6.6 107.6 1.4 113 3.6 122 8 128.6 32 130 49 113 56 86 56 69 49Z", SAND),
        p("M69 49C69.4 43 70.4 38.6 71.8 34.6 88 41 112 41 127.4 34.6 129 39.4 129.8 44 130 49 113 56 86 56 69 49Z", RUST),
        p("M101 7C100 13 100 17 101 21", w=2.6)])
def beanie():
    return "".join([
        p("M63.4 50C66 30 82 10 104 9.6 122 9.6 131.6 30 134 50Z", BERRY),
        p("M82 46C83 35 89 23 97 15.4M100.6 47C101.4 36 103 26 106 16.4M118 46C119 35 117 25.6 113 17.4", stroke="#74406a", w=2.6),
        p("M61.6 43.6C82 50 116 50 135.6 43.2 139.4 47 140 53.6 137.4 57.4 116 64.6 82 64.6 59.4 58 56.6 54 57.6 47.4 61.6 43.6Z", CREAM),
        p("M70 50.4v7.6M82 52.4v7.8M94 53.4v7.8M106 53.4v7.8M118 52v7.8M129 49.4v7.6", stroke="#cfc8b0", w=2.4),
        p("M98 7.4C97 2 101 -0.6 104.4 0 107 -2 112.6 -0.8 113.4 3 117 4.6 116.8 10 113.8 11.6 113 15.4 107.4 16.6 105 14.4 101 15.6 97.2 12 98 7.4Z", CREAM)])
def climbing_helmet():
    return "".join([
        p("M60 55C58 26 77 3 100 3S141 26 139.6 54C114 62 86 62 60 55Z", CORAL),
        p("M100 3C122 3 141 26 139.6 54 134 56 127.6 57.6 121 58.6 126 38 118 14 100 3Z", "#c85a2d", None),
        p("M60 55C58 26 77 3 100 3S141 26 139.6 54C114 62 86 62 60 55Z"),
        p("M73 26l5-7M124.6 25.6l-5-7M84 17l4-4.4M114 16.6l-4-4.4", w=3.4),
        p("M59.4 40C84 47 115 47 140 39.4V48.4C115 56 84 56 59.4 49Z", "#3b4a43"),
        p("M87 36.6C87 33.4 89 32 91.6 32H108C110.6 32 112.6 33.4 112.6 36.6V54C112.6 57.2 110.6 58.6 108 58.6H91.6C89 58.6 87 57.2 87 54Z", CREAM),
        f'<circle cx="99.8" cy="45.3" r="8" fill="{SUN}" stroke="{INK}" stroke-width="2.8"/>', p("M96 43.6l3.6-3", stroke="#fff", w=2.6)])
def bike_helmet():
    return "".join([
        p("M56 57C52 28 73 4 101 4 130 4 145.6 28 142.6 55.4 117 49.6 81 50 56 57Z", SKY),
        p("M101 4C130 4 145.6 28 142.6 55.4 137.6 54.2 132 53.4 126 52.8 130 34 121 14 101 4Z", "#62abc9", None),
        p("M56 57C52 28 73 4 101 4 130 4 145.6 28 142.6 55.4 117 49.6 81 50 56 57Z"),
        p("M97 44C94.6 32 95.6 20 100 11.6 105 20 106.4 32 104.4 44Z", INK, INK, 2), p("M78 45C75.4 34 79 22 87 14.4 88 25 87 35 85 44Z", INK, INK, 2),
        p("M123.4 44.4C126 34 122 22 113.6 14.4 113 25 114.4 35 116.4 43.6Z", INK, INK, 2),
        p("M55.6 51.6C81 44.6 117 44.4 143 50.4 144.4 54 144 58.4 142.6 61 117 55 81 55.4 56.4 62.6 54.6 59.4 54.4 55 55.6 51.6Z", CREAM)])
def headband():
    return "".join([
        p("M133 47C142 41 150 41 155 45 151 49.6 146 52.4 139 53.4Z", LAKE), p("M134 50C143 51 149 56 151 62 145 63 139 61 134.4 56Z", LAKE),
        p("M69.4 41.6C86 48.4 109 48.4 125.4 41.6L138 57.6C114 66 82 66 59.4 58.6Z", LAKE),
        p("M65.6 50.6C84 57.8 112 57.6 130.6 50", stroke=SUN, w=4)])
def rain_hat():
    return "".join([
        p("M69 47C71 24 84 5.4 102 5 121 5 129.6 26 131 47Z", SUN),
        p("M86 44C86 30 91 16 100 7M116 44C117 30 113 16 105 7", stroke=SUND, w=2.6),
        p("M66 40C86 47.6 113 47.6 133 40 144 46.6 154 57 158 69 127 57.6 73 57.6 41 69 45 57 55 46.6 66 40Z", SUN),
        p("M53 58C82 49.4 118 49.4 146 58", stroke=SUND, w=2.6)])
def cap():
    return "".join([
        p("M65.6 49C66 26 80 6 101 6S132.6 27 133.6 48C112 54 86 54 65.6 49Z", LAKE),
        p("M80 51.4C78 34 86 17 101 6 115 17 121.6 34 119.6 51.4 106 53.4 93 53.4 80 51.4Z", CREAM),
        p("M88.4 42.6L98.4 28.6 103.4 35 106.2 31.8 112.6 42.6Z", FOREST, INK, 2.4),
        p("M96 7.4C96 4 98.4 2.6 101 2.6S106 4 106 7.4Z", LAKE, w=2.8),
        p("M54 45.4C76 52.4 106 53 130 47.6 133.6 53 125 63 97 63.4 67 63.8 45.6 57.4 46 50.4 46.2 46.4 50 44.4 54 45.4Z", LAKE),
        p("M57 52C76 57.8 104 58.4 122 54.4", stroke="#2f7d95", w=2.4)])
def flower(x, y, r, petal, core=SUN, turn=0):
    pet = "".join(e(n(x + r * .72 * math.cos(math.radians(a + turn))), n(y + r * .72 * math.sin(math.radians(a + turn))), n(r * .52), n(r * .52), petal, INK, 2.4) for a in range(0, 360, 72))
    inner = f'<circle cx="{x}" cy="{y}" r="{n(r * .72)}" fill="{petal}"/>'
    return pet + inner + f'<circle cx="{x}" cy="{y}" r="{n(r * .4)}" fill="{core}" stroke="{INK}" stroke-width="2"/>'
def leaf(x, y, a): return g(f"translate({x} {y}) rotate({a})", p("M0 0C3 -6 10 -6 14 0 10 5 3 5 0 0Z", FOREST, w=2.4))
def flower_crown():
    return "".join([p("M60 55C82 64 116 64 138 54", stroke=INK, w=6.4), p("M60 55C82 64 116 64 138 54", stroke=FOREST, w=2.6),
        leaf(69, 54, -70), leaf(88, 57, -95), leaf(105, 57, -75), leaf(122, 55, -100), leaf(76, 62, 100), leaf(118, 62, 70),
        flower(62, 54, 9, CORAL), flower(79, 59.6, 9.6, "#fffdf5", turn=20), flower(98, 61.4, 11, SUN, RUST, 10), flower(117, 59.4, 9.6, "#e58fa6", turn=30), flower(135.4, 53, 9, "#fffdf5")])

# ---- outfits ------------------------------------------------------------
def neckerchief(): return scarf()
def knit_scarf():
    marks = "".join(
        p(d, stroke=CREAM, w=4.4) for d in ("M47 119.4L42 128", "M67 128.4L64 137.6", "M89 132.8L88 142", "M112 132.8L113 142", "M134 128.4L137 137.6", "M153.4 119.4L158 128"))
    return "".join([
        p("M57 134C54.6 143 53.6 151 53.8 159.6 60 161.8 69.4 162.8 76.4 162.4 77.2 153 79 146 82.6 139Z", LAKE),
        p("M57 149.6C63 151.6 70.6 152.6 77.4 152.6", stroke=CREAM, w=4.4),
        p("M56 161v4.6M62.6 162.4v4.8M69.2 163v4.8M75 163v4.6", w=3),
        p("M34.6 103C54 119 75 126.6 100 127 125 126.6 146 119 164.6 103 171 108 174.6 116 173.6 122.6 152 139 128 147.4 100 147.4S46 139 25 122.6C24.4 116 28 108 34.6 103Z", LAKE),
        marks])
def bandana():
    dots = "".join(f'<circle cx="{x}" cy="{y}" r="2.5" fill="{CREAM}"/>' for x, y in
        ((46, 120), (62, 130), (80, 136.4), (100, 138.6), (120, 136.4), (138, 130), (154, 120), (72, 142.6), (90, 149.4), (110, 149.4), (128, 142.6), (100, 160)))
    return p("M34.6 104C54 120 76 128.6 100 129 124 128.6 145 120 164.6 104 168.6 107.6 171.4 112 172 116.4 150 131 127 151 104 170.6 101 173 98 173 95.4 170.6 72 151 48 131 27 116.4 27.6 112 30.4 107.6 34.6 104Z", BERRY) + dots
def wrap(y=108, dip=132):
    """Outline of a garment that covers the belly from height y down."""
    right, left = cut(SEGS[6], at_y(SEGS[6], y))[1], cut(SEGS[1], at_y(SEGS[1], y))[0]
    (rx, ry) = right[0]
    return line([right, SEGS[7], SEGS[0], left]) + f"C56 {dip - 9} 78 {dip} 100 {dip} 122 {dip} 146 {dip - 9} {n(rx)} {n(ry)}Z"
def collar(fill):
    return (p("M34.6 104C54 119 76 127.6 99 128.6L82 145C60 139.6 42 131 27.6 118.4 28 112.6 30.4 107.6 34.6 104Z", fill)
            + p("M164.6 104C146 119 124 127.6 101 128.6L118 145C140 139.6 158 131 171.6 118.4 171.2 112.6 168.8 107.6 164.6 104Z", fill))
def raincoat():
    pocket = "M{0} 151H{1}V160C{1} 163 {2} 164.6 {3} 164.6S{0} 163 {0} 160Z"
    return "".join([p(wrap(), SUN), p("M100 131V176", w=2.8),
        "".join(f'<circle cx="107" cy="{y}" r="2.7" fill="{RUST}" stroke="{INK}" stroke-width="2"/>' for y in (148, 161)),
        p("M52 151.6H78V155.4H52Z", SUND, w=2.6), p("M54 155.4V163.4C54 165 55 166 56.6 166H73.4C75 166 76 165 76 163.4V155.4", w=2.6),
        p("M122 151.6H148V155.4H122Z", SUND, w=2.6), p("M124 155.4V163.4C124 165 125 166 126.6 166H143.4C145 166 146 165 146 163.4V155.4", w=2.6),
        collar(SUND)])
def plaid_shirt():
    def across(y, color, w):
        l, r = edge(y)
        return p(f"M{n(l + 2.4)} {y}C{n(l + 34)} {y + 8} {n(r - 34)} {y + 8} {n(r - 2.4)} {y}", stroke=color, w=w)
    down = "".join(p(f"M{x} {a}C{x + b} {a + 14} {x + b} 160 {x + c} {z}", stroke=col, w=w) for x, a, b, c, z, col, w in (
        (50, 122, -4, -3, 168, "#8f4325", 7), (72, 131, -3, -2, 172, "#8f4325", 7), (128, 131, 3, 2, 172, "#8f4325", 7), (150, 122, 4, 3, 168, "#8f4325", 7),
        (61, 128, -4, -3, 171, SAND, 1.8), (84, 134, -2, -1, 173, SAND, 1.8), (116, 134, 2, 1, 173, SAND, 1.8), (139, 128, 4, 3, 171, SAND, 1.8)))
    return "".join([p(wrap(), RUST, None), across(132, "#8f4325", 7), across(150, "#8f4325", 7), across(141, SAND, 1.8), across(159, SAND, 1.8), down, p(wrap()),
        p("M93.6 131.8H106.4V175.8H93.6Z", RUST, w=2.8), "".join(f'<circle cx="100" cy="{y}" r="2.3" fill="{CREAM}"/>' for y in (150, 163)), collar(RUST)])
def binoculars():
    barrel = lambda x: "".join([p(f"M{x-9} 143C{x-9} 140 {x-7} 138.6 {x-5} 138.6H{x+5}C{x+7} 138.6 {x+9} 140 {x+9} 143L{x+11.4} 161H{x-11.4}Z", "#46564e"),
        e(x, 162.4, 11.6, 9.4, "#46564e", INK), e(x, 162.6, 6.6, 5.4, SKY, INK, 2.4), p(f"M{x-3} 161.6l2.6-1.8", stroke="#fff", w=2)])
    return "".join([p("M33 109C46 124 64 134 84 141M167 109C154 124 136 134 116 141", stroke=INK, w=9), p("M33 109C46 124 64 134 84 141M167 109C154 124 136 134 116 141", stroke=WOOD, w=3.6),
        p("M94 145H106V156H94Z", "#2f3d36"), barrel(85), barrel(115)])
def rope():
    coil = lambda d: limb(d, 6.6, SAND)
    twist = "".join(p(f"M{x} {y}l3 -3.4", stroke="#b98f52", w=2.2) for x, y in ((46, 119.4), (60, 126.8), (75, 133.4), (91, 139), (108, 143.6), (126, 147.4), (144, 150), (42, 129.6), (56, 137), (71, 143.4), (87, 149), (104, 153.6), (122, 157), (140, 159.4)))
    return "".join([coil("M29.6 119C62 140 112 158 167 161"), coil("M33.6 108.4C66 130 116 148 171 150.6"), twist,
        p("M107 150C113 147.6 120 150 121 155.6L121.8 163.4C121.8 168.4 118.4 170.8 114.4 170.8 110 170.8 107 168 106.6 163.6Z", stroke=INK, w=8.4),
        p("M107 150C113 147.6 120 150 121 155.6L121.8 163.4C121.8 168.4 118.4 170.8 114.4 170.8 110 170.8 107 168 106.6 163.6Z", stroke=SKY, w=3.4)])
def race_bib():
    return "".join([p("M66 131C88 136 112 136 134 131L136 165C112 170 88 170 64 165Z", SNOW), p("M66 131C88 136 112 136 134 131L134.6 141.4C112 146.4 88 146.4 65.4 141.4Z", CORAL),
        p("M92 150.4H107.4L98 163.6", w=4.6), "".join(f'<circle cx="{x}" cy="{y}" r="1.9" fill="{INK}"/>' for x, y in ((71, 137), (129, 137), (69.6, 160.6), (130.4, 160.6)))])

# ---- companions ---------------------------------------------------------
def dog():
    ear = "M-10 -43C-18 -46 -22.6 -36 -19.6 -26.6 -14 -24 -10.4 -30 -9.6 -36Z"
    return "".join([limb("M12 -7C20 -8 23 -14 21 -20", 4.4, "#cf9360"), p("M-12 0C-16.4 -4 -13 -22 -7 -26H7C13 -22 16.4 -4 12 0Z", "#cf9360", w=2.8),
        p("M-5.4 -22C-7 -15 -6 -9 0 -7 6 -9 7 -15 5.4 -22Z", CREAM, None), e(-6.4, -1.6, 5.4, 3.6, CREAM, INK, 2.4), e(6.4, -1.6, 5.4, 3.6, CREAM, INK, 2.4),
        e(0, -33.4, 13.4, 12, "#cf9360", INK, 2.8), p(ear, BARK, w=2.6), g("scale(-1 1)", p(ear, BARK, w=2.6)),
        e(0, -28.6, 7.4, 5.6, CREAM), e(0, -31.4, 3, 2.2, INK), p("M-3.4 -27.4Q0 -24.4 3.4 -27.4", w=2), f'<circle cx="-5.8" cy="-36" r="1.9" fill="{INK}"/><circle cx="5.8" cy="-36" r="1.9" fill="{INK}"/>',
        p("M-8 -20.6Q0 -16.6 8 -20.6", stroke=INK, w=6), p("M-8 -20.6Q0 -16.6 8 -20.6", stroke=RUST, w=2.6)])
def marmot():
    fur = "#b87a4b"
    return "".join([limb("M12 -5C19 -4 23 -8 22.6 -14", 5, BARK), f'<circle cx="-8.6" cy="-44.6" r="3.8" fill="{BARK}" stroke="{INK}" stroke-width="2.4"/><circle cx="8.6" cy="-44.6" r="3.8" fill="{BARK}" stroke="{INK}" stroke-width="2.4"/>',
        p("M-13 0C-18.4 -6 -16.4 -22 -12 -29 -14 -40 -8 -47.6 0 -47.6S14 -40 12 -29C16.4 -22 18.4 -6 13 0Z", fur, w=2.8), p("M-8 -3C-10.6 -9 -8.6 -18 0 -19.4 8.6 -18 10.6 -9 8 -3 4 -1.6 -4 -1.6 -8 -3Z", CREAM, None),
        e(0, -31.6, 8, 6, CREAM), p("M-2.6 -28.6H2.6V-24.8H-2.6ZM0 -28.6V-24.8", "#fff", w=1.4), e(0, -34.6, 3.2, 2.3, INK), f'<circle cx="-6" cy="-38.8" r="1.9" fill="{INK}"/><circle cx="6" cy="-38.8" r="1.9" fill="{INK}"/>',
        p("M-13.4 -18C-10 -14 -6.4 -14.4 -4.6 -17M13.4 -18C10 -14 6.4 -14.4 4.6 -17", w=2.6), e(-7, -0.8, 5.6, 3.2, BARK, INK, 2.4), e(7, -0.8, 5.6, 3.2, BARK, INK, 2.4)])
def hedgehog():
    pts = []
    for i in range(23):
        a = math.radians(188 + i * 7.4); r = 1 if i % 2 else 1.24
        pts.append(f"{n(-1 + 16.6 * r * math.cos(a))} {n(-3 + 19 * r * math.sin(a))}")
    return "".join([e(-10, -1, 4, 2.6, BARK, INK, 2.2), e(9, -1, 4, 2.6, BARK, INK, 2.2), p("M" + "L".join(pts) + "L10 -2H-17Z", WOOD, w=2.6),
        p("M-14 -9l2-4M-7 -13l1.6-4M-6 -6l1.6-4M1 -14l1-4", stroke=SAND, w=2.2),
        p("M4 -2.4C1 -12 7 -17.6 13 -14.6 17.4 -12 20 -8.6 24 -7 26.4 -4 22.6 -1 18 -1H6Z", CREAM, w=2.6), f'<circle cx="24.4" cy="-6.6" r="2.6" fill="{INK}"/><circle cx="13.4" cy="-9.4" r="1.8" fill="{INK}"/>',
        e(10.6, -5.4, 2.6, 1.8, "#f3a88e")])
def butterfly(x, y, flip=False, fly=False, rot=0):
    up_, low = "M0 -1C-3 -13 -14 -17 -17.4 -11 -19.4 -5 -10 1 0 1Z", "M0 0C-8 0 -13 4 -11.6 9 -9 13.6 -1 9 0 2Z"
    half = lambda: p(up_, CORAL, w=2.6) + p(low, SUN, w=2.6) + f'<circle cx="-11.6" cy="-8.4" r="2.2" fill="{CREAM}"/>'
    return g(f"translate({x} {y}) rotate({rot + 10}) scale(.92)", half(), g("scale(-1 1)", half()), p("M0 -5V8", w=4), p("M-0.6 -6C-1.6 -11 -4 -13 -6 -13M0.6 -6C1.6 -11 4 -13 6 -13", w=2))
GROUND = {"dog": dog, "marmot": marmot, "hedgehog": hedgehog}
def companion(kind, x, y, flip=False, fly=False, rot=0):
    """Fliers use the spot of the pose, the others stand on the ground at the left."""
    if kind == "bird": return bird(x, y, .86, flip, fly, rot)
    if kind == "butterfly": return butterfly(x, y, flip, fly, rot)
    if kind in GROUND: return g("translate(16.5 203.5) scale(.94)", GROUND[kind]())
    return ""

HEADS = {"scout-hat": scout_hat, "beanie": beanie, "climbing-helmet": climbing_helmet, "bike-helmet": bike_helmet,
         "headband": headband, "rain-hat": rain_hat, "cap": cap, "flower-crown": flower_crown}
OUTFITS = {"neckerchief": neckerchief, "knit-scarf": knit_scarf, "bandana": bandana, "raincoat": raincoat,
           "plaid-shirt": plaid_shirt, "binoculars": binoculars, "rope": rope, "race-bib": race_bib}
COMPANIONS = ("bird", "butterfly", "dog", "marmot", "hedgehog")

# look -> colour, headwear, outfit, companion
LOOKS = {
    "scout": ("meadow", "scout-hat", "neckerchief", "bird"), "summit": ("granite", "climbing-helmet", "rope", "marmot"),
    "trail-run": ("sunset", "headband", "race-bib", "butterfly"), "bike": ("gorse", "bike-helmet", "bandana", "dog"),
    "winter": ("glacier", "beanie", "knit-scarf", "bird"), "rain": ("fir", "rain-hat", "raincoat", "hedgehog"),
    "bloom": ("heather", "flower-crown", None, "butterfly"), "explorer": ("meadow", "cap", "binoculars", "hedgehog"),
}
