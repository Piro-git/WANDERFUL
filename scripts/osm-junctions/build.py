#!/usr/bin/env python3
"""Build a range-readable walking junction archive from timestamped OSM PBFs."""
import argparse
import gzip
import hashlib
import itertools
import json
import math
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone
import xml.etree.ElementTree as ET

# Match the reader in backend/src/dynamicResearch/junctionArchive.js.
TILE_BYTES = 2 * 1024 * 1024
INDEX_BYTES = 4 * 1024 * 1024
KEPT = {'highway', 'footway', 'foot', 'access', 'barrier', 'foot:conditional', 'access:conditional'}


def encoded(value):
    return json.dumps(value, separators=(',', ':'), sort_keys=True).encode()


def timestamp(value):
    date = datetime.fromisoformat(value.replace('Z', '+00:00'))
    if date.tzinfo is None:
        raise ValueError('OSM snapshot needs a time zone')
    return date.astimezone(timezone.utc)


def tile(lat, lon, scale=20):
    row = min(180 * scale - 1, math.floor(lat * scale) + 90 * scale)
    column = min(360 * scale - 1, math.floor(lon * scale) + 180 * scale)
    return row * 360 * scale + column


def permitted(tags):
    # Conservative upstream filter. The backend checks the retained tags again.
    return (not {'barrier', 'foot:conditional', 'access:conditional'}.intersection(tags)
            and tags.get('foot', tags.get('access')) in (None, 'yes', 'permissive', 'designated'))


def stage(db, stream, snapshot):
    db.executescript('''
        PRAGMA journal_mode=OFF;
        PRAGMA synchronous=OFF;
        CREATE TABLE nodes(id INTEGER PRIMARY KEY, tile INTEGER, record BLOB);
        CREATE TABLE ways(id INTEGER PRIMARY KEY, record BLOB);
        CREATE TABLE links(node INTEGER, way INTEGER);
    ''')
    events = ET.iterparse(stream, events=('start', 'end'))
    root = next(events)[1]
    last = {'node': 0, 'way': 0}
    latest = snapshot + timedelta(minutes=5)
    for event, elem in events:
        if event != 'end' or elem.tag not in last:
            continue
        kind = elem.tag
        key = int(elem.attrib['id'])
        if key <= last[kind] or (kind == 'node' and last['way']):
            raise ValueError('Use sorted current extracts with consistent versions at shared borders')
        last[kind] = key
        tags = {t.get('k'): t.get('v') for t in elem.findall('tag') if t.get('k') in KEPT}
        record = dict(type=kind, id=key, version=int(elem.attrib['version']),
                      timestamp=elem.attrib['timestamp'], tags=tags)
        if record['version'] < 1 or timestamp(record['timestamp']) > latest:
            raise ValueError('Missing version or inconsistent edit time')
        if kind == 'node':
            lat, lon = float(elem.attrib['lat']), float(elem.attrib['lon'])
            if not (-90 <= lat <= 90 and -180 <= lon <= 180):
                raise ValueError('Invalid node coordinates')
            if permitted(tags):
                record.update(lat=lat, lon=lon)
                db.execute('INSERT INTO nodes VALUES (?,?,?)', (key, tile(lat, lon), encoded(record)))
        elif permitted(tags) and tags.get('footway') not in ('sidewalk', 'crossing'):
            refs = [int(n.get('ref')) for n in elem.findall('nd')]
            if 2 <= len(refs) <= 500:
                # Missing or restricted nodes disqualify the entire way, including
                # restrictions across tile boundaries. Never manufacture a short way.
                unique = set(refs)
                query = 'SELECT count(*) FROM nodes WHERE id IN (' + ','.join('?' * len(unique)) + ')'
                if db.execute(query, tuple(unique)).fetchone()[0] == len(unique):
                    record['nodes'] = refs
                    db.execute('INSERT INTO ways VALUES (?,?)', (key, encoded(record)))
                    db.executemany('INSERT INTO links VALUES (?,?)', ((n, key) for n in unique))
        root.clear()
    db.execute('CREATE INDEX by_node ON links(node,way)')


def tiles(db):
    # Only node identities shared by multiple ways can become junctions. Keep
    # every complete adjacent way so the reader can count distinct arms.
    rows = db.execute('''
        SELECT n.tile, n.id, n.record, w.id, w.record FROM
          (SELECT node FROM links GROUP BY node HAVING count(*) >= 2) shared
          JOIN nodes n ON n.id=shared.node JOIN links l ON l.node=n.id
          JOIN ways w ON w.id=l.way ORDER BY n.tile,n.id,w.id
    ''')
    for cell, group in itertools.groupby(rows, key=lambda row: row[0]):
        nodes, ways = {}, {}
        size = 2
        for _, nid, node, wid, way in group:
            for table, key, record in ((nodes, nid, node), (ways, wid, way)):
                if key not in table:
                    table[key] = record
                    size += len(record) + 1
            if len(nodes) + len(ways) >= 6000 or size > TILE_BYTES:
                raise ValueError('Tile exceeds reader limits, retaining previous generation')
        yield cell, b'[' + b','.join(itertools.chain(nodes.values(), ways.values())) + b']'


def publish(db, output, folder, snapshot):
    write_archive(tiles(db), output, folder, snapshot)


def write_archive(groups, output, folder, snapshot, name='current.json', schema=1):
    index = output / name
    if index.exists() and timestamp(json.loads(index.read_bytes())['snapshot']) > snapshot:
        raise ValueError('Refusing to replace a newer snapshot')
    rows, digest = [], hashlib.sha256()
    temp = folder / 'tiles.bin'
    with temp.open('wb') as archive:
        for cell, data in groups:
            chunk = gzip.compress(data, compresslevel=5, mtime=0)
            rows.append([cell, len(chunk), hashlib.sha256(chunk).hexdigest()])
            digest.update(chunk)
            archive.write(chunk)
    generation = digest.hexdigest()
    manifest = encoded(dict(schema=schema, snapshot=snapshot.isoformat(), generation=generation, tiles=rows))
    if not rows or len(rows) > 48000 or len(manifest) > INDEX_BYTES:
        raise ValueError('Empty or oversized index, retaining previous generation')
    (folder / name).write_bytes(manifest)
    # The only mutable object is switched last. Readers can finish against the
    # prior immutable archive even while a refresh is being published.
    os.replace(temp, output / (generation + '.bin'))
    os.replace(folder / name, index)
    print(f'{len(rows)} tiles, {sum(row[1] for row in rows)} compressed bytes, snapshot {snapshot.isoformat()}')


def build(output, inputs):
    times = [timestamp(subprocess.check_output(
        ['osmium', 'fileinfo', '-g', 'header.option.timestamp', path], text=True).strip()) for path in inputs]
    now = datetime.now(timezone.utc)
    if min(times) < now - timedelta(days=7) or max(times) > now + timedelta(minutes=5):
        raise ValueError('Missing or stale OSM snapshot')
    if max(times) - min(times) > timedelta(minutes=5):
        raise ValueError('Use extracts from the same refresh')
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as name:
        folder = Path(name)
        filtered = []
        for i, path in enumerate(inputs):
            target = folder / f'{i}.osm.pbf'
            subprocess.run(['osmium', 'tags-filter', path, 'w/highway=path,track,bridleway', '-o', target], check=True)
            filtered.append(target)
        db = sqlite3.connect(folder / 'work.sqlite')
        try:
            command = ['osmium', 'merge' if len(filtered) > 1 else 'cat', *filtered, '-f', 'osm']
            with subprocess.Popen(command, stdout=subprocess.PIPE) as proc:
                stage(db, proc.stdout, min(times))
                if proc.wait():
                    raise ValueError('Failed to read OSM input')
            with tempfile.TemporaryDirectory(dir=output) as staging:
                publish(db, output, Path(staging), min(times))
        finally:
            db.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('extracts', nargs='+', type=Path)
    args = parser.parse_args()
    build(args.output, args.extracts)
