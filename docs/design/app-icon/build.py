"""Draws the app icon from the approved Buddy portrait: python3 build.py

Writes app-icon.svg, app-icon-dark.svg and app-icon-tinted.svg next to this file.
render.sh turns them into the three PNG files of the app."""
import re
from pathlib import Path

HERE = Path(__file__).parent
portrait = (HERE / "../mascot/svg/buddy-head.svg").read_text()
BUDDY = re.search(r"(<g .*</g>)", portrait, re.S).group(1)
INK = "#1f2b25"


def scene(sky, sun, peaks, hills, far):
    """Everything behind Buddy. No ink outlines: only Buddy gets them, so the face reads first."""
    top, bottom = sky
    return f"""<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>
<rect width="1024" height="1024" fill="url(#sky)"/>
{sun}
<path d="M-60 800L96 528Q122 488 150 526L330 800Z" fill="{far}"/>
<path d="M700 800L884 470Q910 430 938 468L1130 800Z" fill="{far}"/>
<path d="M53 604L96 528Q122 488 150 526L200 602Q176 634 150 606 126 640 100 606 78 632 53 604Z" fill="{peaks}"/>
<path d="M838 552L884 470Q910 430 938 468L990 556Q962 588 938 558 912 592 886 558 862 584 838 552Z" fill="{peaks}"/>
<path d="M-20 770Q250 690 512 742T1044 730V1044H-20Z" fill="{hills}"/>"""


def icon(back, buddy=BUDDY):
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
{back}
<g transform="translate(-134 12) scale(6.46)">{buddy}</g>
</svg>
"""


def grey(svg):
    """The system tints the light parts, so the drawing only keeps its brightness."""
    def level(match):
        value = match.group(1)
        value = "".join(c * 2 for c in value) if len(value) == 3 else value
        r, g, b = (int(value[i:i + 2], 16) for i in (0, 2, 4))
        y = round(0.299 * r + 0.587 * g + 0.114 * b)
        return f"#{y:02x}{y:02x}{y:02x}"
    return re.sub(r"#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b", level, svg)


SUN = '<circle cx="842" cy="190" r="150" fill="#fff" fill-opacity="0.22"/><circle cx="842" cy="190" r="100" fill="#ffd66b"/>'
MOON = '<circle cx="842" cy="190" r="140" fill="#fff" fill-opacity="0.07"/><circle cx="842" cy="190" r="88" fill="#f4e9c4"/>'
STARS = "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#fff" fill-opacity="{o}"/>'
                for x, y, r, o in [(120, 150, 8, .8), (262, 84, 6, .6), (210, 292, 6, .5), (668, 96, 6, .6), (958, 356, 7, .6), (70, 366, 6, .5)])

day = icon(scene(("#8fd3ee", "#dff3ee"), SUN, "#ffffff", "#5fae6e", "#9fd2c0"))
night = icon(scene(("#0d2430", "#1d4a45"), MOON + STARS, "#a9c9c6", "#1f5a41", "#2c5f5b"))
(HERE / "app-icon.svg").write_text(day)
(HERE / "app-icon-dark.svg").write_text(night)
(HERE / "app-icon-tinted.svg").write_text(grey(icon(scene(("#0c0c0c", "#262626"), MOON, "#6a6a6a", "#303030", "#3a3a3a"))))
