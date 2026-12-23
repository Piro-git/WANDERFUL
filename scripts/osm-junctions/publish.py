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
    if (manifest['schema'] != (2 if name == PLACES else 1) or not DIGEST.fullmatch(generation)
            or not 1 <= len(tiles) <= 48000):
        raise ValueError('Invalid index')
    binary = folder / (generation + '.bin')
    digest = hashlib.sha256()
    previous = -1
    with binary.open('rb') as stream:
        for cell, length, checksum in tiles:
            if (type(cell) is not int or not previous < cell < (1440 * 2880 if name == PLACES else 3600 * 7200)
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


class R2:
    def __init__(self):
        account = os.environ['R2_ACCOUNT_ID']
        self.bucket = os.environ['JUNCTIONS_R2_BUCKET']
        origin = urlsplit(os.environ['DYNAMIC_HIKING_JUNCTIONS_ARCHIVE'])
        if (not re.fullmatch('[a-f0-9]{32}', account) or not self.bucket
                or origin.scheme != 'https' or not origin.hostname or origin.netloc != origin.hostname
                or origin.query or origin.fragment or origin.path.rstrip('/') != '/junctions'):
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
        listing = json.loads(self.aws('list-objects-v2', '--prefix', PREFIX))
        if listing['IsTruncated']:
            raise ValueError('Too many objects, check retention')
        return {obj['Key'][len(PREFIX):]: obj['Size'] for obj in listing.get('Contents', [])}

    def current(self, name):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / name
            self.aws('get-object', '--key', PREFIX + name, str(path))
            return json.loads(path.read_bytes())

    def put(self, path, name=None):
        name = name or path.name
        mime = {'.json': 'application/json', '.bin': 'application/octet-stream',
                '.txt': 'text/plain; charset=utf-8'}[path.suffix]
        self.aws('put-object', '--key', PREFIX + name, '--body', str(path),
                 '--content-type', mime, '--cache-control',
                 'public, max-age=86400, immutable, no-transform' if path.suffix == '.bin'
                 else 'no-cache, no-transform')

    def check_index(self, index):
        connection = http.client.HTTPSConnection(self.host, timeout=15)
        try:
            connection.request('GET', '/' + PREFIX + index.name, headers={'Accept-Encoding': 'identity'})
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
            connection.request('GET', '/' + PREFIX + name,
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


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--publish', action='store_true', help='Upload to configured R2 storage')
    parser.add_argument('--places', action='store_true', help='Select the optional named-place archive')
    args = parser.parse_args()
    name = PLACES if args.places else INDEX
    if args.publish:
        publish(args.folder, R2(), name)
        print('Published archive index after public range checks')
    else:
        validate(args.folder, name)
        print('Local archive verified')
