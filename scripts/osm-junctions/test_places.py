import csv
from datetime import datetime, timedelta, timezone
import gzip
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, call

from build_places import build
from publish import INDEX, PLACES, publish, validate


class PlacesTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.out = self.root / 'out'
        self.now = datetime.now(timezone.utc)
        self.stamp = self.now.isoformat()
        (self.root / 'timestamps.txt').write_text(self.stamp + '\n')
        (self.root / 'snapshot.txt').write_text(self.stamp)
        self.rows = [
            ['node', 7, 2, self.stamp, '51.87', '10.68', '', '', json.dumps({
                'name': 'Peak, North', 'name:de': 'Gipfel', 'natural': 'peak',
                'operator': 'ignored', 'contact:website': 'ignored'})],
            ['way', 7, 1, self.stamp, '51.86', '10.68', '', '', json.dumps({
                'name': 'Lake', 'access': 'private', 'water': 'lake'})],
            ['node', 8, 1, self.stamp, '51.86', '10.68', '', '', '{"tourism":"camp_site"}']]

    def generate(self):
        with (self.root / 'places.csv').open('w', newline='') as stream:
            csv.writer(stream).writerows(self.rows)
        build(self.out, self.root)

    def test_round_trip_and_separate_manifest(self):
        self.generate()
        manifest, binary = validate(self.out, PLACES)
        self.assertEqual(manifest['schema'], 2)
        self.assertEqual(manifest['tiles'][0][0], (414 + 720) * 2880 + 85 + 1440)
        node, way = json.loads(gzip.decompress(binary.read_bytes()))
        self.assertEqual(node['tags'], {'name': 'Peak, North', 'name:de': 'Gipfel', 'natural': 'peak'})
        self.assertEqual(way['center'], {'lat': 51.86, 'lon': 10.68})
        self.assertEqual(way['tags']['access'], 'private')
        self.rows.reverse()
        self.generate()
        self.assertEqual(validate(self.out, PLACES)[0], manifest)
        self.assertFalse((self.out / INDEX).exists())
        storage = Mock()
        storage.inventory.return_value = {PLACES: 100, INDEX: 200}
        storage.current.return_value = manifest
        publish(self.out, storage, PLACES)
        storage.current.assert_called_once_with(PLACES)
        self.assertEqual(storage.put.call_args_list[-1], call(self.out / PLACES))
        storage.check_index.assert_called_once_with(self.out / PLACES)

    def test_failed_build_preserves_previous_manifest(self):
        self.generate()
        original = (self.out / PLACES).read_bytes()
        for value in ('nan', '91', 'bad'):
            self.rows[0][4] = value
            with self.assertRaises(ValueError):
                self.generate()
        self.rows.clear()
        with self.assertRaises(ValueError):
            self.generate()
        self.assertEqual((self.out / PLACES).read_bytes(), original)

    def test_stale_mixed_or_relabelled_timestamps_are_rejected(self):
        old = (self.now - timedelta(days=8)).isoformat()
        for times, snapshot in [([old], old), ([old, self.stamp], self.stamp),
                                ([self.stamp, (self.now + timedelta(minutes=6)).isoformat()], self.stamp)]:
            (self.root / 'timestamps.txt').write_text('\n'.join(times))
            (self.root / 'snapshot.txt').write_text(snapshot)
            with self.assertRaises(ValueError):
                self.generate()


if __name__ == '__main__':
    unittest.main()
