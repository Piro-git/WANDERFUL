"""Writes onboarding-prototype.html, a clickable draft of the "choose your buddy" step.

It stacks the same layers the app would use, so it also proves that every part fits every pose.
"""
import json, pathlib
import figure
from build import *
from wardrobe import *

T = {  # German labels, in display order
 "looks": [("scout", "Pfadfinder"), ("summit", "Gipfel"), ("trail-run", "Trailrun"), ("bike", "Radtour"), ("winter", "Winter"), ("rain", "Regen"), ("bloom", "Sommer"), ("explorer", "Entdecker")],
 "color": [("meadow", "Wiese"), ("fir", "Tanne"), ("glacier", "Gletscher"), ("sunset", "Abendrot"), ("heather", "Heide"), ("gorse", "Ginster"), ("granite", "Granit"), ("blossom", "Blüte")],
 "head": [("", "Ohne"), ("scout-hat", "Wanderhut"), ("beanie", "Mütze"), ("cap", "Kappe"), ("climbing-helmet", "Kletterhelm"), ("bike-helmet", "Radhelm"), ("headband", "Stirnband"), ("rain-hat", "Regenhut"), ("flower-crown", "Blumenkranz")],
 "outfit": [("", "Ohne"), ("neckerchief", "Halstuch"), ("bandana", "Bandana"), ("knit-scarf", "Strickschal"), ("raincoat", "Regenjacke"), ("plaid-shirt", "Karohemd"), ("binoculars", "Fernglas"), ("rope", "Kletterseil"), ("race-bib", "Startnummer")],
 "friend": [("bird", "Vogel"), ("butterfly", "Schmetterling"), ("dog", "Hund"), ("marmot", "Murmeltier"), ("hedgehog", "Igel"), ("", "Ohne")],
}
figure.ANIMATED = True
def pose(name):
    o = POSES[name]; t = f'translate(0 {o.get("dy", -7)}) rotate({o.get("rot", 0)} 100 176)'
    return dict(back="".join(o["back"]()), t=t, body=body() + face(o.get("face", "happy")), front="".join(o["front"]()),
                friend={k: companion(k, *o["spot"]) for k in COMPANIONS})
data = dict(poses={k: pose(k) for k in POSES}, heads={k: f() for k, f in HEADS.items()}, outfits={k: f() for k, f in OUTFITS.items()},
            colors=COLORS, looks=LOOKS, labels=T)
here = pathlib.Path(__file__).parent
page = (here / "prototype.template.html").read_text().replace("/*DATA*/null", json.dumps(data, separators=(",", ":"), ensure_ascii=False))
(here / "onboarding-prototype.html").write_text(page)
