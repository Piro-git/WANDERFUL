#!/usr/bin/env python3
"""Build a spatial name lookup from the existing OSM places export."""
import argparse
import csv
from datetime import datetime, timedelta, timezone
import itertools
import json
from pathlib import Path
import sqlite3
import tempfile

from build import TILE_BYTES, encoded, tile, timestamp, write_archive

# Share the backend's mapped name tags. No contact details or OSM editor data.
NAMES = {'name', 'name:en', 'name:de', 'official_name', 'short_name'}
TAGS = NAMES | {'natural', 'water', 'tourism', 'historic', 'waterway', 'amenity', 'leisure',
                'wikidata', 'wikipedia', 'wikimedia_commons', 'image', 'ele', 'access',
                'disused', 'abandoned', 'man_made', 'power'}


def place_tiles(db, source, snapshot):
    db.execute('CREATE TABLE places(cell INTEGER, kind TEXT, id INTEGER, data BLOB, PRIMARY KEY(kind,id))')
    for kind, raw_id, version, edited, y, x, _, _, raw_tags in csv.reader(source, strict=True):
        lat, lon, key = float(y), float(x), int(raw_id)
        tags = {k: v for k, v in json.loads(raw_tags).items() if k in TAGS and isinstance(v, str)}
        if not any(tags.get(k) for k in NAMES):
            continue
        if (kind not in ('node', 'way', 'relation') or not 0 < key <= 2**53 - 1
                or int(version) < 1 or timestamp(edited) > snapshot + timedelta(minutes=5)
                or not -90 <= lat <= 90 or not -180 <= lon <= 180):
            raise ValueError('Invalid place record')
        location = dict(lat=lat, lon=lon)
        record = dict(type=kind, id=key, version=int(version), timestamp=edited, tags=tags)
        record.update(location if kind == 'node' else dict(center=location))
        db.execute('INSERT INTO places VALUES (?,?,?,?)', (tile(lat, lon, 8), kind, key, encoded(record)))
    rows = db.execute('SELECT cell, data FROM places ORDER BY cell, kind, id')
    for cell, group in itertools.groupby(rows, key=lambda row: row[0]):
        records = []
        size = 2
        for _, data in group:
            size += len(data) + 1
            if size > TILE_BYTES or len(records) >= 5999:
                raise ValueError('Place tile exceeds reader limits')
            records.append(data)
        yield cell, b'[' + b','.join(records) + b']'


def build(output, places):
    times = [timestamp(t) for t in (places / 'timestamps.txt').read_text().splitlines()]
    snapshot = timestamp((places / 'snapshot.txt').read_text().strip())
    now = datetime.now(timezone.utc)
    if (not times or snapshot != min(times) or max(times) - snapshot > timedelta(minutes=5)
            or snapshot < now - timedelta(days=7) or max(times) > now + timedelta(minutes=5)):
        raise ValueError('Stale or inconsistent places export')
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        folder = Path(temp)
        db = sqlite3.connect(folder / 'work.sqlite')
        try:
            with (places / 'places.csv').open(encoding='utf-8', newline='') as source:
                write_archive(place_tiles(db, source, snapshot), output, folder, snapshot, 'places.json', 2)
        finally:
            db.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('places', type=Path)
    args = parser.parse_args()
    build(args.output, args.places)
