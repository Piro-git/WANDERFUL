import gzip
import hashlib
import json
from datetime import datetime, timedelta, timezone
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, call, patch

from publish import INDEX, NOTICE, MAX_STORED, R2, publish, validate


def sha(data):
    return hashlib.sha256(data).hexdigest()


class PublisherTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.index = self.folder / INDEX
        self.a, self.b = gzip.compress(b'[1]'), gzip.compress(b'[20]')
        data = self.a + self.b
        self.binary = self.folder / (sha(data) + '.bin')
        self.binary.write_bytes(data)
        self.now = datetime.now(timezone.utc)
        self.manifest = dict(schema=1, generation=sha(data), snapshot=self.now.isoformat(),
                             tiles=[[1, len(self.a), sha(self.a)], [2, len(self.b), sha(self.b)]])
        self.save()
        self.store = Mock()
        self.store.inventory.return_value = {}

    def save(self):
        self.index.write_text(json.dumps(self.manifest))

    def test_binary_and_public_ranges_before_index(self):
        publish(self.folder, self.store)
        total = len(self.a + self.b)
        self.assertEqual(self.store.mock_calls, [
            call.inventory(), call.put(NOTICE), call.put(self.binary),
            call.check_range(self.binary.name, 0, len(self.a), total, sha(self.a)),
            call.check_range(self.binary.name, len(self.a), len(self.b), total, sha(self.b)),
            call.put(self.index, self.binary.stem + '.json'), call.put(self.index),
            call.check_index(self.index)])

    def test_failed_probe_preserves_index(self):
        self.store.check_range.side_effect = [None, TimeoutError()]
        with self.assertRaises(TimeoutError):
            publish(self.folder, self.store)
        self.assertEqual(self.store.put.call_args_list, [call(NOTICE), call(self.binary)])

    def test_corruption_and_trailing_bytes_rejected_before_network(self):
        for data in (self.b, self.b + self.a, self.a + self.b + b'x'):
            self.binary.write_bytes(data)
            with self.assertRaises(ValueError):
                publish(self.folder, self.store)
        self.store.inventory.assert_not_called()

    def test_stale_and_duplicate_cells(self):
        self.manifest['snapshot'] = (self.now - timedelta(days=8)).isoformat()
        self.save()
        with self.assertRaises(ValueError):
            validate(self.folder)
        self.manifest['snapshot'] = self.now.isoformat()
        self.manifest['tiles'][1][0] = 1
        self.save()
        with self.assertRaises(ValueError):
            validate(self.folder)

    def test_rejects_snapshot_regression_or_region_loss(self):
        self.store.inventory.return_value = {INDEX: 10}
        for change in (dict(snapshot=(self.now + timedelta(seconds=1)).isoformat()),
                       dict(tiles=[[1], [3]])):
            self.store.current.return_value = {**self.manifest, **change}
            with self.assertRaises(ValueError):
                publish(self.folder, self.store)
        self.store.put.assert_not_called()

    def test_retention_and_stored_size(self):
        for inventory in ({'other.bin': MAX_STORED}, {self.binary.name: 1}):
            self.store.inventory.return_value = inventory
            with self.assertRaises(ValueError):
                publish(self.folder, self.store)
        self.store.put.assert_not_called()

    @patch.dict('os.environ', R2_ACCOUNT_ID='a' * 32, JUNCTIONS_R2_BUCKET='test',
                DYNAMIC_HIKING_JUNCTIONS_ARCHIVE='https://maps.example.org/junctions/')
    @patch('publish.http.client.HTTPSConnection')
    def test_anonymous_origin_probe(self, connection):
        store = R2()
        client = connection.return_value
        response = client.getresponse.return_value
        response.status = 206
        response.read.return_value = b'abc'
        headers = {'Content-Range': 'bytes 2-4/10'}
        response.getheader.side_effect = headers.get
        store.check_range('test.bin', 2, 3, 10, sha(b'abc'))
        client.request.assert_called_once_with('GET', '/junctions/test.bin',
                                               headers={'Range': 'bytes=2-4', 'Accept-Encoding': 'identity'})
        for status, span, encoding, content in (
                (200, 'bytes 2-4/10', 'identity', b'abc'), (206, 'bytes 0-2/10', 'identity', b'abc'),
                (206, 'bytes 2-4/10', 'gzip', b'abc'), (206, 'bytes 2-4/10', 'identity', b'xyz')):
            response.status = status
            headers.update({'Content-Range': span, 'Content-Encoding': encoding})
            response.read.return_value = content
            with self.assertRaises(ValueError):
                store.check_range('test.bin', 2, 3, 10, sha(b'abc'))
        self.assertEqual(client.close.call_count, 5)
        response.status = 200
        with self.assertRaises(ValueError):
            store.check_index(self.index)
        response.read.return_value = self.index.read_bytes()
        store.check_index(self.index)


if __name__ == '__main__':
    unittest.main()
