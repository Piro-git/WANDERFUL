"""Writes the mascot files. Usage: python3 build.py

svg/    the approved-style mascot in six poses
looks/  eight finished looks in the waving pose
parts/  the same pose as stackable layers: colour, outfit, headwear, companion (in this order)
"""
import pathlib
from figure import *
from wardrobe import COLORS, HEADS, OUTFITS, COMPANIONS, LOOKS, companion

BOX = "-8 -12 214 224.7"  # same 200:210 ratio as the current wf.mascot asset
CLASSIC = ("meadow", None, "neckerchief", "bird")

def fold_map():
    # three panels with the calculated route running across them
    return "".join([
        p("M52 124L82 133V176L52 167Z", MINT), p("M82 133L116 124V167L82 176Z", CREAM), p("M116 124L148 133V176L116 167Z", MINT),
        p("M52 156L62 143 70 152 76 146 82 154V176L52 167Z", FOREST, None),
        p("M52 124L82 133V176L52 167Z"), p("M82 133L116 124V167L82 176Z"), p("M116 124L148 133V176L116 167Z"),
        p("M90 162C98 166 106 160 104 152 102 144 112 140 120 146 128 152 126 160 136 156", stroke=RUST, w=3.4, extra=' stroke-dasharray="0.1 6"'),
        f'<circle cx="90" cy="162" r="3.6" fill="{SNOW}" stroke="{INK}" stroke-width="2.4"/>',
        p("M136 158C130 150 129.4 147.6 129.4 145.4 129.4 141.6 132.4 139 136 139S142.6 141.6 142.6 145.4C142.6 147.6 142 150 136 158Z", SUN, w=2.4)])

# pose -> what is behind the body, how the body stands, what is in front, where a flier sits
POSES = {
    "wave": dict(back=lambda: [shadow(98, 66), limb("M78 164V182"), limb("M122 164V182"), boot(75, 189, True, -10), boot(123, 189),
                               part("arm", arm((42, 143), (24, 139), (11, 122), (9.5, 103))), limb("M160 146C171 146 178 139 182 130")],
                 rot=-2.5, front=lambda: [stick(185, 60, 180, 197), fist(182.4, 127, 2)], spot=(185.5, 49)),
    "map": dict(back=lambda: [shadow(), limb("M78 164V182"), limb("M122 164V182"), boot(76, 189, True), boot(124, 189)], rot=2.5,
                front=lambda: [g("translate(0 -3.5)", limb("M37 137C32 143 34 149 43 149"), limb("M163 137C169 143 167 151 158 152"),
                                 fold_map(), fist(49, 148, 180), fist(151, 153))], spot=(137, 112)),
    "walk": dict(back=lambda: [shadow(100, 64), part("leg-back", limb("M84 162C78 170 72 174 66 180"), boot(58, 186, False, 24)),
                               part("leg-front", limb("M120 162C126 170 130 174 134 180"), boot(136, 186, False, -16)),
                               part("arm", arm((44, 138), (35, 150), (25, 150), (18, 138), -1)),
                               limb("M160 146C171 144 177 138 181 130")],
                 rot=5, dy=-8, front=lambda: [stick(176, 60, 189, 196), fist(182.4, 127, -4)], spot=(20, 42, True, True, -8)),
    "jump": dict(back=lambda: [shadow(100, 40, 204), limb("M80 158C78 168 72 172 66 176"), limb("M120 158C122 168 128 172 134 176"),
                               boot(64, 184, True, -26), boot(136, 184, False, -26), part("arm", arm((42, 138), (26, 131), (16, 112), (12, 92))),
                               part("arm-2", arm((158, 138), (174, 131), (184, 112), (188, 92), -1))],
                 dy=-7.5, face="joy", front=lambda: [p("M27 36l-5-9M42 25l-1-10M16 53l-9-4", stroke=SUN, w=4)], spot=(177, 24, False, True, 8)),
    "oops": dict(back=lambda: [shadow(), limb("M78 164V182"), limb("M122 164V182"), boot(76, 189, True), boot(124, 189),
                               limb("M44 128C24 132 16 146 34 152"), limb("M160 142C190 140 194 92 160 62")],
                 rot=-4, face="oops", front=lambda: [fist(41, 152, 180), fist(153, 58, 215)], spot=(13, 192.5, True)),
}
def dye(s, color):
    for a, b in zip(COLORS["meadow"], COLORS[color]): s = s.replace(a, b)
    return s
def stand(pose, *c):
    o = POSES[pose]
    return up(*c, rot=o.get("rot", 0), dy=o.get("dy", -7))
def up(*c, rot=0, dx=0, dy=-7): return g(f"translate({dx} {dy}) rotate({rot} 100 176)", *c)
def draw(d, k): return d[k]() if k else ""

def buddy(pose="wave", look=CLASSIC):
    color, head, outfit, friend = look; o = POSES[pose]
    return dye(svg(*o["back"](), stand(pose, body(), face(o.get("face", "happy")), draw(OUTFITS, outfit), draw(HEADS, head)),
                   *o["front"](), companion(friend, *o["spot"]), box=BOX), color)
def portrait(look=CLASSIC):
    """Close-up without limbs, for round avatars and small sizes."""
    color, head, outfit, _ = look
    return dye(svg(up(body(), face(), draw(OUTFITS, outfit), draw(HEADS, head), rot=-2.5, dy=0), box="16 6 168 176.4" if not head else "7 -9 184 193.2"), color)

if __name__ == "__main__":
    root = pathlib.Path(__file__).parent
    def save(path, s): (root / path).parent.mkdir(parents=True, exist_ok=True); (root / path).write_text(s)
    for name in POSES: save(f"svg/buddy-{name}.svg", buddy(name))
    save("svg/buddy-head.svg", portrait())
    for name, look in LOOKS.items(): save(f"looks/{name}.svg", buddy("wave", look))
    o = POSES["wave"]
    for c in COLORS: save(f"parts/1-color/{c}.svg", dye(svg(*o["back"](), stand("wave", body(), face()), *o["front"](), box=BOX), c))
    for k in OUTFITS: save(f"parts/2-outfit/{k}.svg", svg(stand("wave", OUTFITS[k]()), box=BOX))
    for k in HEADS: save(f"parts/3-headwear/{k}.svg", svg(stand("wave", HEADS[k]()), box=BOX))
    for k in COMPANIONS: save(f"parts/4-companion/{k}.svg", svg(companion(k, *o["spot"]), box=BOX))
