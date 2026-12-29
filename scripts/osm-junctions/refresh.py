#!/usr/bin/env python3
"""Refresh independent hiking map regions, one download at a time."""
import argparse
from datetime import date
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

import build
import build_terrain
from publish import CATALOG, INDEX, REGION, publish_region, validate, with_region

SOURCE = 'https://download.geofabrik.de/'


def due(regions, days, today=None):
    """Spread a long list over several daily runs, always inside the seven-day limit."""
    turn = (today or date.today()).toordinal() % days
    return [region for i, region in enumerate(sorted(set(regions))) if i % days == turn]


def download(region, folder):
    extract = folder / 'source.osm.pbf'
    for url, path in ((region + '-latest.osm.pbf', extract), (region + '.poly', folder / 'source.poly')):
        subprocess.run(['curl', '-fsSL', '--proto', '=https', '--retry', '3', '-o', path, SOURCE + url], check=True)
    return extract


def refresh(region, root=None):
    if not REGION.fullmatch(region):
        raise ValueError('Invalid region path')
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        extract = download(region, folder)
        output = root / region if root else folder / 'out'
        build.build(output, [extract], loop_connectors=True)
        build_terrain.build(output, [extract])
        if not root:
            publish_region(output, region)
            return
        for name in (INDEX, 'walks.json', 'woods.json', 'water.json'):
            manifest, _ = validate(output, name)
        path = root / CATALOG
        old = json.loads(path.read_bytes()) if path.exists() else None
        shutil.copyfile(Path(__file__).with_name('NOTICE.txt'), root / 'NOTICE.txt')
        new = folder / CATALOG
        new.write_text(json.dumps(with_region(old, region, manifest), separators=(',', ':')))
        shutil.move(new, path)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('regions', nargs='+', help='Geofabrik paths such as europe/austria')
    parser.add_argument('--rotate', type=int, choices=range(1, 6), default=1, metavar='DAYS')
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument('--output', type=Path, help='Keep the archives in a local directory')
    target.add_argument('--publish', action='store_true', help='Upload to configured R2 storage')
    args = parser.parse_args()
    failed = []
    for region in due(args.regions, args.rotate):
        try:
            refresh(region, args.output)
        except (OSError, ValueError, subprocess.CalledProcessError) as error:
            # The other regions stay independent of one failed source.
            print(f'{region} kept its previous archive: {type(error).__name__}')
            failed.append(region)
    if failed:
        raise SystemExit(f'{len(failed)} regions failed')
