import gzip
import hashlib
import io
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest

from build import publish, stage, timestamp, tiles

STAMP = '2026-07-12T12:00:00Z'
META = f'version="1" timestamp="{STAMP}" user="not retained" uid="123"'


def osm(*, restriction='', way_tags='', missing=False):
    a = ['<osm>']
    for i in range(1, 5 if not missing else 4):
        tag = restriction if i == 4 else ''
        a.append(f'<node id="{i}" {META} lat="52" lon="{10 + i/100}">{tag}</node>')
    a.append(f'<way id="21" {META}><nd ref="1"/><nd ref="2"/><nd ref="3"/><tag k="highway" v="path"/></way>')
    a.append(f'<way id="22" {META}><nd ref="2"/><nd ref="4"/><tag k="highway" v="track"/>{way_tags}</way></osm>')
    return io.BytesIO(''.join(a).encode())


class BuilderTests(unittest.TestCase):
    def database(self, stream):
        db = sqlite3.connect(':memory:')
        self.addCleanup(db.close)
        stage(db, stream, timestamp(STAMP))
        return db

    def test_only_shared_node_and_full_ways_survive(self):
        (cell, data), = tiles(self.database(osm()))
        self.assertEqual(cell, 2840 * 7200 + 3800)
        self.assertNotIn(b'not retained', data)
        self.assertNotIn(b'uid', data)
        node, first, second = json.loads(data)
        self.assertEqual(node['id'], 2)
        self.assertEqual(first['nodes'], [1, 2, 3])
        self.assertEqual(second['nodes'], [2, 4])

    def test_restrictions_and_incomplete_ways_never_supply_forks(self):
        for args in (dict(restriction='<tag k="barrier" v="gate"/>'),
                     dict(restriction='<tag k="access" v="private"/>'),
                     dict(way_tags='<tag k="foot:conditional" v="no @ (winter)"/>'),
                     dict(way_tags='<tag k="foot" v="no"/>'), dict(missing=True)):
            self.assertEqual(list(tiles(self.database(osm(**args)))), [])

    def test_publish_is_reproducible_and_empty_or_older_inputs_preserve_current(self):
        db = self.database(osm())
        with tempfile.TemporaryDirectory() as name:
            folder = Path(name)
            staging = folder / 'stage'
            staging.mkdir()
            publish(db, folder, staging, timestamp(STAMP))
            original = (folder / 'current.json').read_bytes()
            meta = json.loads(original)
            body = (folder / (meta['generation'] + '.bin')).read_bytes()
            self.assertEqual(hashlib.sha256(body).hexdigest(), meta['generation'])
            self.assertEqual(gzip.decompress(body), next(tiles(db))[1])
            publish(db, folder, staging, timestamp(STAMP))
            with self.assertRaises(ValueError):
                publish(db, folder, staging, timestamp('2026-07-11T00:00:00Z'))
            with self.assertRaises(ValueError):
                publish(self.database(osm(missing=True)), folder, staging, timestamp(STAMP))
            self.assertEqual((folder / 'current.json').read_bytes(), original)


if __name__ == '__main__':
    unittest.main()
