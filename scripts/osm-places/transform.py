#!/usr/bin/env python3
"""Turns `osmium export -f geojsonseq` output into CSV rows for osm_places.places.

Rows keep only what backend/src/dynamicResearch/places.js reads from an
Overpass element: identity, version, edit time, a center coordinate (Overpass
`out center` uses the bounding-box center for ways and relations) and a small
allow-list of tags. Standard library only, so it runs on any CI runner.
"""
import csv
import json
import sys
from datetime import datetime, timezone

NAME_KEYS = ("name", "name:en", "name:de", "official_name", "short_name")
# Same kinds as `categories` in places.js: each kind lists alternative tag sets,
# and a row has the kind when every pair of one alternative matches.
KINDS = {
    "viewpoint": [[("tourism", "viewpoint")]],
    "peak": [[("natural", "peak")]],
    "waterfall": [[("waterway", "waterfall")]],
    "lake": [[("water", "lake")]],
    "hut": [[("tourism", "alpine_hut")]],
    "landmark": [[("historic", "monument")]],
    "castle": [[("historic", "castle")], [("historic", "ruins")]],
    "cave": [[("natural", "cave_entrance")]],
    "gorge": [[("natural", "gorge")]],
    "rock": [[("natural", "rock")], [("natural", "cliff")], [("natural", "bare_rock")], [("natural", "stone")]],
    "food": [[("amenity", "restaurant")], [("amenity", "cafe")], [("amenity", "biergarten")], [("tourism", "alpine_hut")]],
    "swimming": [[("leisure", "bathing_place")], [("leisure", "swimming_area")]],
    "spring": [[("natural", "spring")]],
    "alpine_hut": [[("tourism", "alpine_hut")]],
    "wilderness_hut": [[("tourism", "wilderness_hut")]],
    "campsite": [[("tourism", "camp_site")]],
    "emergency_shelter": [[("amenity", "shelter"), ("shelter_type", "basic_hut")]],
}
# Named features that are rarely hiking destinations and would only bloat the table.
SKIPPED_NAMED = {("tourism", v) for v in ("information", "apartment", "hotel", "guest_house", "hostel",
                                          "motel", "chalet", "caravan_site")} | \
                {("historic", v) for v in ("milestone", "boundary_stone")}
STAY_KINDS = {"alpine_hut", "wilderness_hut", "campsite", "emergency_shelter"}
KEPT_TAGS = set(NAME_KEYS) | {
    "tourism", "natural", "waterway", "water", "historic", "amenity", "shelter_type",
    "access", "disused", "abandoned", "impromptu", "informal", "tents",
    "wikidata", "wikipedia", "wikimedia_commons", "image", "operator", "website", "contact:website", "ele",
    "leisure", "boundary", "place", "man_made", "mountain_pass",
}
# Mirrors the osmium tags-filter in extract.sh. Exported member nodes of ways
# carry their own unrelated tags and must not become rows.
ANY_VALUE = {"tourism", "natural", "historic", "water", "mountain_pass"}
SOME_VALUES = {
    "waterway": {"waterfall"}, "amenity": {"shelter", "restaurant", "cafe", "biergarten"},
    "leisure": {"park", "nature_reserve", "bathing_place", "swimming_area"}, "boundary": {"protected_area", "national_park"},
    "place": {"locality", "hamlet", "village", "isolated_dwelling"}, "man_made": {"tower", "cross"},
}


def selected(tags):
    return any(k in tags for k in ANY_VALUE) or any(tags.get(k) in v for k, v in SOME_VALUES.items())


def coordinates(geometry):
    stack = [geometry["coordinates"]]
    while stack:
        value = stack.pop()
        if value and isinstance(value[0], (int, float)):
            yield value
        else:
            stack.extend(value)


def center(geometry):
    points = list(coordinates(geometry))
    if not points:
        return None
    if geometry["type"] == "Point":
        return points[0][1], points[0][0]
    lons = [p[0] for p in points]
    lats = [p[1] for p in points]
    return (min(lats) + max(lats)) / 2, (min(lons) + max(lons)) / 2


def pg_array(values):
    return "{" + ",".join('"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"' for v in values) + "}"


def main():
    writer = csv.writer(sys.stdout)
    seen = set()
    for line in sys.stdin:
        line = line.lstrip("\x1e").strip()
        if not line:
            continue
        feature = json.loads(line)
        props = feature.get("properties") or {}
        osm_type, osm_id = props.pop("@type", None), props.pop("@id", None)
        version, timestamp = props.pop("@version", None), props.pop("@timestamp", None)
        if osm_type not in ("node", "way", "relation") or not isinstance(osm_id, int) or osm_id <= 0:
            continue
        if not isinstance(version, int) or version < 1 or not timestamp:
            continue
        # Closed ways can be exported as both line and area; keep one row per object.
        if (osm_type, osm_id) in seen:
            continue
        tags = {k: v for k, v in props.items() if k in KEPT_TAGS and isinstance(v, str)}
        if not selected(tags):
            continue
        kinds = [k for k, alternatives in KINDS.items()
                 if any(all(tags.get(a) == b for a, b in pairs) for pairs in alternatives)]
        names = sorted({tags[k] for k in NAME_KEYS if tags.get(k)})
        if not names and not any(k in STAY_KINDS for k in kinds):
            continue
        if not kinds and any((k, v) in SKIPPED_NAMED for k, v in tags.items()):
            continue
        if isinstance(timestamp, int):
            timestamp = datetime.fromtimestamp(timestamp, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        point = center(feature["geometry"])
        if point is None:
            continue
        seen.add((osm_type, osm_id))
        writer.writerow([osm_type, osm_id, version, timestamp, f"{point[0]:.7f}", f"{point[1]:.7f}",
                         pg_array(kinds), pg_array(names), json.dumps(tags, ensure_ascii=False, sort_keys=True)])


if __name__ == "__main__":
    main()
