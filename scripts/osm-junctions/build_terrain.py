#!/usr/bin/env python3
"""Build woodland and walking-graph tiles from OSM PBFs and their .poly outlines."""
import argparse
from array import array
from collections import defaultdict
import json
import math
from pathlib import Path
import struct
import subprocess
import tempfile

from build import TILE_BYTES, snapshot_of, write_archive
from router_cost import SAC, Heights, costs

# One bit per 0.0001 degree, the precision the backend rounds route samples to.
# Rasterizing on that grid gives the same answer as the source polygon.
GRID = 10000
SIDE = 500
ROW = 63
COLUMNS = 7200
FULL = (1 << SIDE) - 1
WOOD = ('landuse=forest', 'natural=wood')
TRAILS = {'path', 'track', 'bridleway'}
WALKWAYS = {'footway', 'pedestrian', 'cycleway'}
QUIET = {'living_street', 'residential', 'service', 'unclassified', 'road'}
BUSY = {'tertiary', 'tertiary_link', 'secondary', 'secondary_link', 'primary', 'primary_link'}
PAVED = {'paved', 'asphalt', 'concrete', 'paving_stones', 'sett', 'cobblestone'}
# Mirrored by the reader in backend/src/dynamicResearch/walkingLoops.js. Paths
# rated SAC T2 to T6 follow as kinds 5 to 9.
TRAIL, WALKWAY, STREET, ROAD, STEPS, RATED = range(6)
LOCATED = 'opl,add_metadata=false,locations_on_ways=true'
EDGE = struct.Struct('<qiiqiiHBBHH')


def osmium(*args):
    subprocess.run(['osmium', *map(str, args)], check=True)


def lines(*args):
    with subprocess.Popen(['osmium', *map(str, args)], stdout=subprocess.PIPE, text=True, encoding='utf-8') as proc:
        yield from proc.stdout
        if proc.wait():
            raise ValueError('Failed to read OSM input')


def outline(path):
    """Rings of an Osmosis polygon file as (is_hole, [(lon, lat), ...])."""
    rings, ring = [], None
    for line in path.read_text().splitlines()[1:]:
        text = line.strip()
        if text == 'END':
            if ring is None:
                break
            ring = None
        elif text and ring is None:
            ring = []
            rings.append((text.startswith('!'), ring))
        elif text:
            lon, lat = map(float, text.split())
            ring.append((lon, lat))
    if not rings or any(len(r) < 3 for _, r in rings):
        raise ValueError('Expected a region outline beside every extract')
    return rings


def spans(rings):
    """Even-odd grid runs (row, first column, end column) of one polygon."""
    crossings = defaultdict(list)
    for ring in rings:
        x1, y1 = ring[-1]
        for x2, y2 in ring:
            if y1 != y2:
                (ax, ay), (bx, by) = ((x1, y1), (x2, y2)) if y1 < y2 else ((x2, y2), (x1, y1))
                slope = (bx - ax) / (by - ay)
                for row in range(math.ceil(ay), math.ceil(by)):
                    crossings[row].append(ax + (row - ay) * slope)
            x1, y1 = x2, y2
    for row, xs in crossings.items():
        xs.sort()
        for a, b in zip(xs[::2], xs[1::2]):
            first, end = math.ceil(a), math.ceil(b)
            if first < end:
                yield row, first, end


def grid(ring):
    return [((lon + 180) * GRID, (lat + 90) * GRID) for lon, lat in ring]


class Bits:
    """Sparse bitmap, kept as one integer per tile row."""
    def __init__(self):
        self.tiles = {}

    def fill(self, row, first, end):
        south, y = divmod(row, SIDE)
        while first < end:
            west, x = divmod(first, SIDE)
            stop = min(end, (west + 1) * SIDE)
            cell = south * COLUMNS + west
            if cell not in self.tiles:
                self.tiles[cell] = [0] * SIDE
            self.tiles[cell][y] |= (1 << (x + stop - first)) - (1 << x)
            first = stop

    def add(self, rings):
        for run in spans([grid(ring) for ring in rings]):
            self.fill(*run)

    def at(self, lon, lat):
        row, column = round((lat + 90) * GRID), round((lon + 180) * GRID)
        rows = self.tiles.get(row // SIDE * COLUMNS + column // SIDE)
        return bool(rows and rows[row % SIDE] >> (column % SIDE) & 1)


class Coverage:
    """Which grid points lie inside the published outline of a source extract."""
    def __init__(self, regions):
        self.rings = [(hole, grid(ring)) for rings in regions for hole, ring in rings]
        self.bands = defaultdict(list)
        self.border = set()
        for number, (_, ring) in enumerate(self.rings):
            x1, y1 = ring[-1]
            for x2, y2 in ring:
                low, high = sorted((y1, y2))
                for band in range(int(low // SIDE), int(high // SIDE) + 1):
                    self.bands[band].append((number, x1, y1, x2, y2))
                    # Clip the edge to this band, then mark each tile it touches.
                    xs = [x1, x2]
                    if y1 != y2:
                        slope = (x2 - x1) / (y2 - y1)
                        xs = [x1 + (min(max(y, low), high) - y1) * slope for y in (band * SIDE, (band + 1) * SIDE)]
                    for column in range(int(min(xs) // SIDE), int(max(xs) // SIDE) + 1):
                        self.border.add(band * COLUMNS + column)
                x1, y1 = x2, y2

    def row(self, row):
        found = defaultdict(list)
        for number, x1, y1, x2, y2 in self.bands.get(row // SIDE, ()):
            if (y1 > row) != (y2 > row):
                found[number].append((x2 - x1) * (row - y1) / (y2 - y1) + x1)
        return [(self.rings[number][0], sorted(xs)) for number, xs in found.items()]

    def mask(self, cell):
        """None when fully covered, otherwise one integer per row."""
        band, column = divmod(cell, COLUMNS)
        start = column * SIDE

        def bits(row):
            inside = outside = 0
            for hole, xs in self.row(row):
                for a, b in zip(xs[::2], xs[1::2]):
                    first = min(max(math.ceil(a) - start, 0), SIDE)
                    end = min(max(math.ceil(b) - start, 0), SIDE)
                    run = (1 << end) - (1 << first)
                    if hole:
                        outside |= run
                    else:
                        inside |= run
            return inside & ~outside
        if cell not in self.border:
            middle = bits(band * SIDE + SIDE // 2)
            return None if middle == FULL else [0] * SIDE
        return [bits(band * SIDE + y) for y in range(SIDE)]


def fields(line):
    return {part[0]: part[1:] for part in line.rstrip('\n').split(' ')}


def tags_of(text):
    # Only plain ASCII keys and values are compared, so escapes can stay.
    return dict(pair.split('=', 1) for pair in text.split(',')) if text else {}


def is_wood(tags):
    # The filtered extract also contains clearings and other members of a
    # woodland relation. Their own tags decide, not their membership.
    return (tags.get('landuse') == 'forest' or tags.get('natural') == 'wood') and tags.get('area') != 'no'


def woodland(source, folder):
    """Assembled woodland, plus boxes where an area could not be assembled."""
    woods, unknown = Bits(), Bits()
    built = set()
    for line in lines('export', source, '-u', 'type_id', '--geometry-types=polygon',
                      '-f', 'geojsonseq', '-x', 'print_record_separator=false'):
        feature = json.loads(line)
        if not is_wood(feature['properties']):
            continue
        built.add(int(feature['id'][1:]))
        geometry = feature['geometry']
        for rings in [geometry['coordinates']] if geometry['type'] == 'Polygon' else geometry['coordinates']:
            woods.add(rings)
    if not built:
        raise ValueError('No woodland areas found')
    # An incomplete or broken area must become "unknown", never "no wood".
    failed, last = [], {'w': 0, 'r': 0}
    for line in lines('cat', source, '-t', 'way', '-t', 'relation', '-f', 'opl,add_metadata=false'):
        kind, item = line[0], fields(line)
        key = int(item[kind])
        if key <= last[kind]:
            raise ValueError('Use extracts from the same refresh')
        last[kind] = key
        tags = tags_of(item['T'])
        if not is_wood(tags):
            continue
        if kind == 'w':
            refs = item['N'].split(',')
            if len(refs) < 4 or refs[0] != refs[-1]:
                continue
        elif tags.get('type') not in ('multipolygon', 'boundary'):
            continue
        if key * 2 + (kind == 'r') not in built:
            failed.append(kind + str(key))
    if failed:
        ids, part = folder / 'failed.txt', folder / 'failed.osm.pbf'
        ids.write_text('\n'.join(failed))
        # Missing members are expected here, they are why the area failed.
        subprocess.run(['osmium', 'getid', '-r', source, '-i', ids, '-o', part, '-O'], stderr=subprocess.DEVNULL)
        nodes, ways, boxes = {}, {}, set(failed)
        for line in lines('cat', part, '-f', 'opl,add_metadata=false'):
            kind, item = line[0], fields(line)
            key = kind + item[kind]
            if kind == 'n':
                nodes[key] = (float(item['x']), float(item['y']))
                continue
            if kind == 'w':
                ways[key] = [nodes[ref] for ref in item['N'].split(',') if ref in nodes]
                points = ways[key]
            else:
                points = [p for m in item['M'].split(',') for p in ways.get(m.split('@')[0], ())]
            if key in boxes and points:
                xs, ys = zip(*points)
                (west, south), (east, north) = grid([(min(xs), min(ys)), (max(xs), max(ys))])
                for row in range(math.floor(south), math.ceil(north) + 1):
                    unknown.fill(row, math.floor(west), math.ceil(east) + 1)
    return woods, unknown, len(built), len(failed)


def way_kind(tags):
    """How a walking router would see a way, or None if it is not walkable."""
    highway = tags.get('highway')
    if {'foot:conditional', 'access:conditional', 'disused:highway'} & tags.keys():
        return None
    if tags.get('foot', tags.get('access', 'yes')) not in ('yes', 'permissive', 'designated'):
        return None
    if highway in TRAILS | WALKWAYS | {'steps'} and 'sac_scale' in tags:
        # An unknown rating is not evidence of an easy path.
        rating = SAC.get(tags['sac_scale'], 2)
        if rating >= 2:
            return RATED + rating - 2
    if highway == 'steps':
        return STEPS
    if highway in TRAILS:
        return WALKWAY if tags.get('surface') in PAVED else TRAIL
    return (WALKWAY if highway in WALKWAYS else STREET if highway in QUIET
            else ROAD if highway in BUSY else None)


def distance(a, b):
    x1, y1, x2, y2 = map(math.radians, (*a, *b))
    h = math.sin((y2 - y1) / 2) ** 2 + math.cos(y1) * math.cos(y2) * math.sin((x2 - x1) / 2) ** 2
    return 12742000 * math.asin(math.sqrt(min(1, h)))


def walking_graph(source, woods, heights):
    """Contract walkable ways to their shared nodes, per tile."""
    refs, blocked, last = array('q'), set(), 0
    for line in lines('cat', source, '-t', 'node', '-t', 'way', '-f', LOCATED):
        item = fields(line)
        tags = tags_of(item['T'])
        if line[0] == 'n':
            if tags.get('foot', tags.get('access', 'yes')) in ('no', 'private') or tags.get('barrier') in ('wall', 'fence', 'debris'):
                blocked.add(int(item['n']))
        else:
            key = int(item['w'])
            if key <= last:
                raise ValueError('Use extracts from the same refresh')
            last = key
            if way_kind(tags) is not None:
                refs.extend(int(ref[1:ref.index('x')]) for ref in item['N'].split(','))
    ordered = sorted(refs)
    shared = {a for a, b in zip(ordered, ordered[1:]) if a == b}
    del refs, ordered
    tiles = defaultdict(bytearray)
    for line in lines('cat', source, '-t', 'way', '-f', LOCATED):
        item = fields(line)
        tags = tags_of(item['T'])
        kind = way_kind(tags)
        if kind is None:
            continue
        points = []
        for ref in item['N'].split(','):
            at, middle = ref.index('x'), ref.index('y')
            place = ref[middle + 1:]
            points.append((int(ref[1:at]), (float(ref[at + 1:middle]), float(place)) if place else None))
        start = previous = None
        meters = wooded = 0
        trace, steps = [], []
        for number, (key, place) in enumerate(points):
            # Never bridge a missing location or a closed gate.
            if place is None or key in blocked:
                start = previous = None
                continue
            if previous:
                step = distance(previous, place)
                parts = max(1, math.ceil(step / 25))
                hits = sum(woods.at(previous[0] + (place[0] - previous[0]) * (i + 0.5) / parts,
                                    previous[1] + (place[1] - previous[1]) * (i + 0.5) / parts) for i in range(parts))
                meters += step
                trace.append(place)
                steps.append(step)
                wooded += step * hits / parts
            if start is None or key in shared or number == len(points) - 1:
                if start is not None and start[0] != key and 0 < meters < 20000:
                    ends = [(k, round((p[0] + 180) * 1e5), round((p[1] + 90) * 1e5)) for k, p in (start, (key, place))]
                    record = EDGE.pack(*ends[0], *ends[1], max(1, round(meters)), kind, round(9 * wooded / meters),
                                       *(min(65535, max(1, round(c))) for c in costs(trace, steps, tags, heights)))
                    for cell in {y // 5000 * COLUMNS + x // 5000 for _, x, y in ends}:
                        tiles[cell] += record
                start = key, place
                meters = wooded = 0
                trace, steps = [place], []
            previous = place
    if not tiles:
        raise ValueError('No walking connections found')
    return tiles


def graph_tiles(tiles):
    for cell in sorted(tiles):
        records = list(EDGE.iter_unpack(tiles[cell]))
        nodes = sorted({row[at:at + 3] for row in records for at in (0, 3)})
        number = {key: i for i, (key, _, _) in enumerate(nodes)}
        if len(number) != len(nodes):
            raise ValueError('A node has two positions')
        rows = [(number[row[0]], number[row[3]], row[6], row[7] * 10 + row[8], *row[9:]) for row in records]
        # Little-endian columns. Node ids stay exact as doubles. JSON would pass
        # the tile limit in a city as dense as Tokyo.
        data = struct.pack('<II', len(nodes), len(rows)) + b''.join(
            struct.pack(f'<{len(table)}{code}', *column) for table, codes in ((nodes, 'dII'), (rows, 'IIHBHH'))
            for code, column in zip(codes, zip(*table)))
        if len(data) > TILE_BYTES:
            raise ValueError('Walking tile exceeds reader limits')
        yield cell, data


def wood_tiles(woods, unknown, coverage, walked):
    # A covered tile without woodland is stored as well. An absent tile means
    # the archive cannot answer. Skip empty areas nobody can walk through.
    for cell in sorted(woods.tiles.keys() | walked):
        rows = woods.tiles.get(cell) or [0] * SIDE
        known = coverage.mask(cell)
        if cell in unknown.tiles:
            known = [k & ~u | w for k, u, w in zip(known or [FULL] * SIDE, unknown.tiles[cell], rows)]
        planes = [rows]
        if known is not None and any(row != FULL for row in known):
            if not any(known):
                continue
            planes = [[r & k for r, k in zip(rows, known)], known]
        yield cell, b''.join(row.to_bytes(ROW, 'little') for plane in planes for row in plane)


def build(output, inputs, heights=None):
    snapshot = snapshot_of(inputs)
    coverage = Coverage([outline(path.with_name(path.name.removesuffix('.osm.pbf') + '.poly')) for path in inputs])
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as name:
        folder = Path(name)

        def select(label, *filters):
            parts = []
            for i, path in enumerate(inputs):
                parts.append(folder / f'{label}{i}.osm.pbf')
                osmium('tags-filter', path, *filters, '-o', parts[-1])
            if len(parts) == 1:
                return parts[0]
            # Merging first lets a wood across two regions assemble completely.
            merged = folder / f'{label}.osm.pbf'
            osmium('merge', *parts, '-o', merged)
            for part in parts:
                part.unlink()
            return merged
        source = select('woods', *('wr/' + tag for tag in WOOD))
        woods, unknown, built, failed = woodland(source, folder)
        source.unlink()
        source = select('ways', 'w/highway=' + ','.join(sorted(TRAILS | WALKWAYS | QUIET | BUSY | {'steps'})))
        located = folder / 'located.osm.pbf'
        osmium('add-locations-to-ways', '--ignore-missing-nodes', source, '-o', located)
        source.unlink()
        graph = walking_graph(located, woods, Heights(heights or folder / 'heights'))
        located.unlink()
        print(f'{built} woodland areas, {failed} incomplete and marked unknown')
        write_archive(graph_tiles(graph), output, folder, snapshot, 'walks.json', 5)
        write_archive(wood_tiles(woods, unknown, coverage, graph.keys()), output, folder, snapshot, 'woods.json', 3)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('extracts', nargs='+', type=Path)
    parser.add_argument('--heights', type=Path, help='Keep downloaded elevation tiles here for the next build')
    args = parser.parse_args()
    build(args.output, args.extracts, args.heights)
