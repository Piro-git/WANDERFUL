#!/usr/bin/env python3
"""Check a regional junction build locally or explicitly publish it to R2."""
import argparse
from datetime import datetime, timedelta, timezone
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.parse import urlsplit

from build import INDEX_BYTES, TILE_BYTES, timestamp

PREFIX = 'junctions/'
INDEX = 'current.json'
PLACES = 'places.json'
CATALOG = 'regions.json'
# Manifest name to schema and tiles per degree, as the backend reader expects.
FORMATS = {INDEX: (1, 20), PLACES: (2, 8), 'woods.json': (3, 20), 'walks.json': (8, 20), 'water.json': (7, 20)}
REGION = re.compile('[a-z0-9-]+(/[a-z0-9-]+){0,4}')
NOTICE = Path(__file__).with_name('NOTICE.txt')
# Limit retained objects even if an operator forgets to configure expiry.
MAX_STORED = 4_000_000_000
DIGEST = re.compile('[0-9a-f]{64}')


def validate(folder, name=INDEX):
    index = folder / name
    if index.stat().st_size > INDEX_BYTES:
        raise ValueError('Index too large')
    manifest = json.loads(index.read_bytes())
    snapshot = timestamp(manifest['snapshot'])
    now = datetime.now(timezone.utc)
    if not now - timedelta(days=7) <= snapshot <= now + timedelta(minutes=5):
        raise ValueError('Unusable snapshot time')
    generation, tiles = manifest['generation'], manifest['tiles']
    schema, scale = FORMATS[name]
    if (manifest['schema'] != schema or not DIGEST.fullmatch(generation)
            or not 1 <= len(tiles) <= 48000):
        raise ValueError('Invalid index')
    binary = folder / (generation + '.bin')
    digest = hashlib.sha256()
    previous = -1
    with binary.open('rb') as stream:
        for cell, length, checksum in tiles:
            if (type(cell) is not int or not previous < cell < 180 * 360 * scale ** 2
                    or type(length) is not int or not 0 < length <= TILE_BYTES):
                raise ValueError('Invalid tile')
            chunk = stream.read(length)
            if len(chunk) != length or hashlib.sha256(chunk).hexdigest() != checksum:
                raise ValueError('Damaged tile')
            digest.update(chunk)
            previous = cell
        if stream.read(1) or digest.hexdigest() != generation:
            raise ValueError('Invalid generation')
    return manifest, binary


def with_region(catalog, region, manifest):
    """Add one region and the whole degrees its 1/20 degree tiles touch."""
    if not REGION.fullmatch(region):
        raise ValueError('Invalid region path')
    rest = [r for r in catalog['regions'] if r['path'] != region] if catalog else []
    cells = sorted({cell // 7200 // 20 * 360 + cell % 7200 // 20 for cell, _, _ in manifest['tiles']})
    return dict(schema=1, regions=sorted([*rest, dict(path=region, cells=cells)], key=lambda r: r['path']))


class R2:
    def __init__(self, region=''):
        if region and not REGION.fullmatch(region):
            raise ValueError('Invalid region path')
        self.prefix = PREFIX + (region + '/' if region else '')
        account = os.environ['R2_ACCOUNT_ID']
        self.bucket = os.environ['JUNCTIONS_R2_BUCKET']
        origin = urlsplit(os.environ['DYNAMIC_HIKING_JUNCTIONS_ARCHIVE'])
        if (not re.fullmatch('[a-f0-9]{32}', account) or not self.bucket
                or origin.scheme != 'https' or not origin.hostname or origin.netloc != origin.hostname
                or origin.query or origin.fragment or origin.path.removesuffix(CATALOG).rstrip('/') != '/junctions'):
            raise ValueError('Expected an R2 account, bucket and HTTPS /junctions/ directory')
        self.endpoint = f'https://{account}.r2.cloudflarestorage.com'
        self.host = origin.hostname

    def aws(self, operation, *args):
        return subprocess.check_output([
            'aws', 's3api', operation, '--endpoint-url', self.endpoint, '--region', 'auto',
            '--no-cli-pager', '--no-paginate', '--output', 'json', '--bucket', self.bucket, *args
        ], env={**os.environ, 'AWS_REQUEST_CHECKSUM_CALCULATION': 'when_required',
                'AWS_RESPONSE_CHECKSUM_VALIDATION': 'when_required'})

    def inventory(self):
        # Sizes of the whole public prefix. Only keys of this region are shortened,
        # the others still count towards the shared storage ceiling.
        listing = json.loads(self.aws('list-objects-v2', '--prefix', PREFIX))
        if listing['IsTruncated']:
            raise ValueError('Too many objects, check retention')
        return {obj['Key'].removeprefix(self.prefix): obj['Size'] for obj in listing.get('Contents', [])}

    def current(self, name):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / name
            self.aws('get-object', '--key', self.prefix + name, str(path))
            return json.loads(path.read_bytes())

    def put(self, path, name=None):
        name = name or path.name
        mime = {'.json': 'application/json', '.bin': 'application/octet-stream',
                '.txt': 'text/plain; charset=utf-8'}[path.suffix]
        self.aws('put-object', '--key', self.prefix + name, '--body', str(path),
                 '--content-type', mime, '--cache-control',
                 'public, max-age=86400, immutable, no-transform' if path.suffix == '.bin'
                 else 'no-cache, no-transform')

    def check_index(self, index):
        connection = http.client.HTTPSConnection(self.host, timeout=15)
        try:
            connection.request('GET', '/' + self.prefix + index.name, headers={'Accept-Encoding': 'identity'})
            response = connection.getresponse()
            if response.status != 200 or response.read(INDEX_BYTES + 1) != index.read_bytes():
                raise ValueError('Index published but not visible, check origin caching')
        finally:
            connection.close()

    def check_range(self, name, start, length, total, checksum):
        # Exercise the same unsigned, non-redirecting HTTPS access as the backend.
        connection = http.client.HTTPSConnection(self.host, timeout=15)
        span = f'{start}-{start + length - 1}'
        try:
            connection.request('GET', '/' + self.prefix + name,
                               headers={'Range': 'bytes=' + span, 'Accept-Encoding': 'identity'})
            response = connection.getresponse()
            if (response.status != 206 or response.getheader('Content-Range') != f'bytes {span}/{total}'
                    or response.getheader('Content-Encoding', 'identity') != 'identity'
                    or hashlib.sha256(response.read(length + 1)).hexdigest() != checksum):
                raise ValueError('Origin range check failed')
        finally:
            connection.close()


def publish(folder, storage, name=INDEX):
    manifest, binary = validate(folder, name)
    inventory = storage.inventory()
    total = binary.stat().st_size
    index = folder / name
    if name in inventory:
        if inventory[name] > INDEX_BYTES:
            raise ValueError('Stored index too large')
        old = storage.current(name)
        if timestamp(old['snapshot']) > timestamp(manifest['snapshot']):
            raise ValueError('Refusing to replace a newer snapshot')
        cells = {row[0] for row in manifest['tiles']}
        if sum(row[0] in cells for row in old['tiles']) < 0.9 * len(old['tiles']):
            raise ValueError('Unexpected loss of coverage, check the extract list')
    if binary.name in inventory and inventory[binary.name] != total:
        raise ValueError('Unexpected stored size')
    extra = NOTICE.stat().st_size + 2 * index.stat().st_size
    if sum(inventory.values()) + (0 if binary.name in inventory else total) + extra > MAX_STORED:
        raise ValueError('Check storage budget and retention')
    storage.put(NOTICE)
    # Renew the expiry even if no selected map feature changed today.
    storage.put(binary)
    first, last = manifest['tiles'][0], manifest['tiles'][-1]
    storage.check_range(binary.name, 0, first[1], total, first[2])
    if len(manifest['tiles']) > 1:
        storage.check_range(binary.name, total - last[1], last[1], total, last[2])
    # Keep a matching manifest beside each binary for manual recovery.
    storage.put(index, binary.stem + '.json')
    storage.put(index)
    storage.check_index(index)


def publish_region(folder, region):
    """Publish one region completely, then list it for the backend."""
    storage, root = R2(region), R2()
    names = [name for name in (INDEX, 'walks.json', 'woods.json', 'water.json') if (folder / name).exists()]
    for name in names:
        validate(folder, name)
    for name in names:
        publish(folder, storage, name)
    old = root.current(CATALOG) if CATALOG in root.inventory() else None
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp) / CATALOG
        new = with_region(old, region, json.loads((folder / names[-1]).read_bytes()))
        path.write_text(json.dumps(new, separators=(',', ':')))
        root.put(path)
        root.check_index(path)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--publish', action='store_true', help='Upload to configured R2 storage')
    parser.add_argument('--places', action='store_true', help='Select the optional named-place archive')
    parser.add_argument('--terrain', choices=['walks', 'woods', 'water'], help='Select a terrain archive')
    args = parser.parse_args()
    name = PLACES if args.places else args.terrain + '.json' if args.terrain else INDEX
    if args.publish:
        publish(args.folder, R2(), name)
        print('Published archive index after public range checks')
    else:
        validate(args.folder, name)
        print('Local archive verified')
