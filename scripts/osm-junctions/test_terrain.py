from array import array
from datetime import date, datetime, timezone
import gzip
import math
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from build_terrain import Bits, Coverage, FULL, ROW, SIDE, build, distance, is_water, outline, roadside, shores, tags_of, way_kind
from publish import publish_region, validate, with_region
from refresh import due
from router_cost import STEPS, Heights, costs


def slope(folder, name, per_column):
    """A synthetic elevation tile that rises evenly to the east."""
    row = array('h', (round(x * per_column) for x in range(3601)))
    if array('H', [1]).tobytes() == b'\1\0':
        row.byteswap()
    folder.mkdir(exist_ok=True)
    (folder / (name + '.hgt')).write_bytes(row.tobytes() * 3601)


def inside(point, rings):
    hit = False
    for ring in rings:
        for (a, b), (c, d) in zip(ring, ring[-1:] + ring[:-1]):
            if (b > point[1]) != (d > point[1]) and point[0] < (c - a) * (point[1] - b) / (d - b) + a:
                hit = not hit
    return hit


class GridTests(unittest.TestCase):
    def test_bitmap_matches_the_polygon_at_every_lookup_point(self):
        outer = [(10.04373, 50.04113), (10.06333, 50.04593), (10.05813, 50.06073), (10.04023, 50.05723)]
        hole = [(10.04933, 50.04893), (10.05533, 50.05013), (10.05333, 50.05493)]
        woods = Bits()
        woods.add([outer, hole])
        self.assertEqual(len(woods.tiles), 4)
        hits = 0
        for x in range(100395, 100640, 3):
            for y in range(500405, 500612, 3):
                expected = inside((x / 1e4, y / 1e4), [outer, hole])
                self.assertEqual(woods.at(x / 1e4, y / 1e4), expected)
                hits += expected
        self.assertGreater(hits, 500)

    def test_coverage_knows_full_partial_and_foreign_tiles(self):
        region = [(False, [(9.98, 49.98), (10.12, 49.98), (10.12, 50.12), (9.98, 50.12)]),
                  (True, [(10.06, 50.01), (10.07, 50.01), (10.07, 50.02), (10.06, 50.02)])]
        cover = Coverage([region])
        tile = lambda lon, lat: math.floor((lat + 90) * 20) * 7200 + math.floor((lon + 180) * 20)
        self.assertIsNone(cover.mask(tile(10.01, 50.06)))
        self.assertFalse(any(cover.mask(tile(12, 50))))
        partial = cover.mask(tile(10.11, 50.06))
        self.assertTrue(partial[100] & 1)
        self.assertFalse(partial[100] >> 499 & 1)
        holed = cover.mask(tile(10.06, 50.01))
        self.assertFalse(holed[150] >> 150 & 1)
        self.assertEqual(holed[10], FULL)

    def test_waterside_follows_the_distance_to_the_line(self):
        for line in ([(10.041, 50.041), (10.0445, 50.043), (10.0445, 50.046)], [(10.05, 50.05), (10.051, 50.05)],
                     [(10.0499, 60.0499), (10.0502, 60.0501)]):
            water = Bits()
            water.near(line, 60)
            hits = 0
            xs, ys = zip(*line)
            for x in range(round(min(xs) * 1e4) - 25, round(max(xs) * 1e4) + 26):
                for y in range(round(min(ys) * 1e4) - 10, round(max(ys) * 1e4) + 11):
                    point = (x / 1e4, y / 1e4)
                    parts = ((a[0] + (b[0] - a[0]) * i / 400, a[1] + (b[1] - a[1]) * i / 400) for a, b in zip(line, line[1:]) for i in range(401))
                    away = min(distance(point, p) for p in parts)
                    if abs(away - 60) > 0.5:
                        self.assertEqual(water.at(*point), away < 60, (point, away))
                        hits += away < 60
            self.assertGreater(hits, 100)

    def test_only_roads_open_to_traffic_are_loud(self):
        self.assertEqual([roadside(tags_of(t)) for t in ('highway=tertiary', 'highway=primary_link', 'highway=motorway', 'highway=residential',
            'highway=path', 'highway=secondary,tunnel=yes', 'highway=tertiary,motor_vehicle=forestry;private', 'highway=tertiary,vehicle=no',
            'highway=tertiary,access=no,motor_vehicle=yes', 'highway=tertiary,motor_vehicle=destination')],
            [25, 25, 60, None, None, None, None, None, 25, 25])

    def test_only_lasting_water_of_some_size(self):
        self.assertEqual([is_water(tags_of(t)) for t in ('natural=water', 'natural=water,water=lake', 'waterway=riverbank',
            'natural=water,water=wastewater', 'natural=water,intermittent=yes', 'natural=water,intermittent=no', 'landuse=forest')],
            [True, True, True, False, False, True, False])
        water = Bits()
        square = lambda size: [(10, 50), (10 + size, 50), (10 + size, 50 + size), (10, 50 + size), (10, 50)]
        shores(water)([square(0.0003)])
        self.assertFalse(water.tiles)
        shores(water)([square(0.003)])
        self.assertTrue(water.at(9.9995, 50.001))
        self.assertFalse(water.at(10.0015, 50.0015))

    def test_only_walkable_ways(self):
        self.assertEqual([way_kind(tags_of(t)) for t in (
            'highway=path', 'highway=track,surface=asphalt', 'highway=residential', 'highway=tertiary', 'highway=steps',
            'highway=motorway', 'highway=path,access=private', 'highway=path,access=private,foot=yes',
            'highway=path,foot:conditional=no', 'highway=proposed', 'highway=path,sac_scale=mountain_hiking',
            'highway=path,sac_scale=hiking', 'highway=steps,sac_scale=alpine_hiking', 'highway=path,sac_scale=unclear',
            'highway=path,sac_scale=difficult_alpine_hiking')], [0, 1, 2, 3, 4, None, None, 0, None, None, 5, 0, 7, 5, 9])

    def test_costs_follow_slope_direction_and_rating(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            slope(folder, 'S01W071', 3)
            slope(folder, 'S01W072', 0)
            heights = Heights(folder)
            self.assertAlmostEqual(heights.at(-70.5, -0.25), 5400)
            # 3 m per arc second at the equator is close to a 10 percent climb.
            points, steps = [(-70.6, -0.5), (-70.594, -0.5)], [667]
            up, down = costs(points, steps, {'highway': 'path'}, heights)
            self.assertAlmostEqual(up, 667 * 1.83 * 1.35, places=3)
            self.assertAlmostEqual(down, 667 * 1.22 * 1.5, places=3)
            self.assertEqual(costs(points[::-1], steps, {'highway': 'path'}, heights), [down, up])
            flat = [(-71.6, -0.5), (-71.594, -0.5)]
            self.assertEqual(costs(flat, steps, {'highway': 'path'}, heights), [667, 667])
            self.assertEqual(costs(flat, steps, {'highway': 'steps'}, heights), [667 + STEPS] * 2)
            self.assertEqual(costs(flat, steps, {'highway': 'service', 'service': 'driveway'}, heights), [3335, 3335])
            self.assertAlmostEqual(costs(flat, steps, {'highway': 'path', 'sac_scale': 'alpine_hiking'}, heights)[0], 667 * 7.5)
            # A bridge is not as steep as the ground below it.
            self.assertAlmostEqual(costs(points, steps, {'highway': 'path', 'bridge': 'yes'}, heights)[0], 667 * 1.2 * 1.05)

    def test_missing_elevation_is_level_and_a_failed_download_stops_the_build(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            (folder / 'N10E010.hgt').write_bytes(b'\x80\x00' * 3601 * 3601)
            self.assertEqual(costs([(10.1, 10.1), (10.2, 10.1)], [900], {'highway': 'path'}, Heights(folder)), [900, 900])
            with patch('router_cost.subprocess.run', side_effect=subprocess.CalledProcessError(22, 'curl')):
                with self.assertRaises(subprocess.CalledProcessError):
                    Heights(folder).at(11.5, 10.5)

    def test_rotation_and_catalog(self):
        regions = ['europe/a', 'europe/b', 'europe/c', 'asia/d']
        days = [due(regions, 3, date.fromordinal(n)) for n in (900, 901, 902)]
        self.assertEqual(sorted(sum(days, [])), sorted(regions))
        cell = (142 * 20 + 3) * 7200 + 190 * 20 + 7
        catalog = with_region(None, 'europe/b', dict(tiles=[[cell, 1, ''], [cell + 1, 1, '']]))
        self.assertEqual(catalog['regions'], [dict(path='europe/b', cells=[142 * 360 + 190])])
        catalog = with_region(catalog, 'europe/a', dict(tiles=[[cell, 1, '']]))
        self.assertEqual([r['path'] for r in catalog['regions']], ['europe/a', 'europe/b'])
        with self.assertRaises(ValueError):
            with_region(None, '../b', dict(tiles=[]))

    def test_region_is_listed_only_after_its_archives_are_public(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            (folder / 'woods.json').write_text('{"tiles":[[1,2,""]]}')
            with patch('publish.R2') as store, patch('publish.validate'), patch('publish.publish') as send:
                store.return_value.inventory.return_value = {}
                send.side_effect = TimeoutError
                with self.assertRaises(TimeoutError):
                    publish_region(folder, 'europe/b')
                store.return_value.put.assert_not_called()
                send.side_effect = None
                publish_region(folder, 'europe/b')
                store.return_value.put.assert_called_once()


@unittest.skipUnless(shutil.which('osmium'), 'needs osmium-tool')
class BuildTests(unittest.TestCase):
    def test_extract_to_tiles(self):
        stamp = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        nodes = {1: (10.01, 50.01), 2: (10.03, 50.01), 3: (10.03, 50.03), 4: (10.01, 50.03),
                 5: (10.005, 50.02), 6: (10.02, 50.02), 7: (10.04, 50.02), 8: (10.02, 50.04),
                 9: (10.041, 50.041), 10: (10.044, 50.044), 14: (10.005, 50.0202), 15: (10.02, 50.0202), 16: (10.045, 50.02), 17: (10.045, 50.045), 18: (10.022, 50.0201), 19: (10.04, 50.0201), 11: (10.012, 50.012), 12: (10.014, 50.012), 13: (10.014, 50.014)}
        ways = [(21, [1, 2, 3, 4, 1], ''), (22, [5, 6, 7], 'highway=path'),
                (23, [6, 8], 'highway=residential'), (24, [9, 10], ''),
                (26, [11, 12, 13, 11], 'landuse=meadow'), (27, [14, 15], 'waterway=stream'),
                (28, [6, 8], 'waterway=drain'), (29, [16, 17], 'waterway=stream,intermittent=yes'), (32, [18, 19], 'highway=secondary,foot=no')]
        xml = [f'<osm version="0.6">']
        meta = f'version="1" timestamp="{stamp}"'
        xml += [f'<node id="{i}" {meta} lon="{x}" lat="{y}"/>' for i, (x, y) in nodes.items()]
        for key, refs, tag in ways:
            tags = ''.join('<tag k="{}" v="{}"/>'.format(*pair.split('=')) for pair in tag.split(',') if pair)
            xml.append(f'<way id="{key}" {meta}>' + ''.join(f'<nd ref="{r}"/>' for r in refs) + tags + '</way>')
        # Way 25 is outside the extract, so this wood cannot be assembled.
        xml.append(f'<relation id="30" {meta}><member type="way" ref="21" role="outer"/><member type="way" ref="26" role="inner"/>'
                   '<tag k="type" v="multipolygon"/><tag k="landuse" v="forest"/></relation>')
        xml.append(f'<relation id="31" {meta}><member type="way" ref="24" role="outer"/><member type="way" ref="25" role="outer"/>'
                   '<tag k="type" v="multipolygon"/><tag k="natural" v="wood"/></relation></osm>')
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            (folder / 'a.osm').write_text(''.join(xml))
            subprocess.run(['osmium', 'cat', folder / 'a.osm', '-o', folder / 'a.osm.pbf',
                            '--output-header', 'osmosis_replication_timestamp=' + stamp], check=True)
            (folder / 'a.poly').write_text('a\n1\n 10.0 50.0\n 10.2 50.0\n 10.2 50.2\n 10.0 50.2\nEND\nEND\n')
            self.assertEqual(len(outline(folder / 'a.poly')[0][1]), 4)
            slope(folder / 'heights', 'N50E010', 1)
            build(folder / 'out', [folder / 'a.osm.pbf'], folder / 'heights')
            manifest, binary = validate(folder / 'out', 'walks.json')
            raw = gzip.decompress(binary.read_bytes())
            self.assertEqual(struct.unpack_from('<II', raw), (4, 3))
            self.assertEqual(struct.unpack_from('<4d', raw, 8), (5, 6, 7, 8))
            table = list(zip(*(struct.unpack_from('<3' + code, raw, at) for code, at in zip('IIHBHHBB', (72, 84, 96, 102, 105, 111, 117, 120)))))
            west, east, street = ([*row[:3], row[3] // 10, row[3] % 10, *row[4:]] for row in table)
            self.assertEqual([west[:2], east[:2], street[:2]], [[0, 1], [1, 2], [1, 3]])
            self.assertAlmostEqual(west[2], 1072, delta=3)
            self.assertEqual([west[3], street[3]], [0, 2])
            self.assertEqual([west[4], east[4], street[4]], [6, 4, 4])
            # Climbing east costs more than coming back, the street runs north.
            self.assertGreater(west[5], west[6])
            self.assertEqual(street[5:7], [street[2]] * 2)
            # The western path follows a stream. A drain and a dry bed do not count.
            self.assertEqual([west[7], east[7], street[7]], [9, 0, 0])
            # The eastern one runs beside a road with traffic, apart from its first metres.
            self.assertEqual([west[8], east[8], street[8]], [0, 8, 0])
            manifest, binary = validate(folder / 'out', 'water.json')
            raw = gzip.decompress(binary.read_bytes())
            self.assertEqual([raw[y * ROW + (x >> 3)] >> (x & 7) & 1 for x, y in ((100, 200), (100, 204), (100, 206), (300, 200))], [1, 1, 0, 0])
            manifest, binary = validate(folder / 'out', 'woods.json')
            raw = gzip.decompress(binary.read_bytes())
            self.assertEqual(len(raw), 2 * SIDE * ROW)
            bit = lambda plane, x, y: raw[(plane * SIDE + y) * ROW + (x >> 3)] >> (x & 7) & 1
            self.assertEqual([bit(0, 200, 200), bit(1, 200, 200)], [1, 1])
            self.assertEqual([bit(0, 135, 125), bit(1, 135, 125)], [0, 1])
            self.assertEqual([bit(0, 50, 50), bit(1, 50, 50)], [0, 1])
            self.assertEqual([bit(0, 420, 420), bit(1, 420, 420)], [0, 0])
            (folder / 'a.poly').unlink()
            with self.assertRaises(FileNotFoundError):
                build(folder / 'out', [folder / 'a.osm.pbf'], folder / 'heights')


if __name__ == '__main__':
    unittest.main()
