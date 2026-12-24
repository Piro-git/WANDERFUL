"""Estimate how a Valhalla-style walking router weighs one connection.

Geoapify does not publish its cost model. Its measured hiking routes agree with the
default pedestrian costing of the open-source router Valhalla, including the elevation
data below, except that graded mountain paths are used at their usual extra cost.
Tables and grade formula: Valhalla, MIT License, Copyright (c) 2018 Valhalla
contributors, Copyright (c) 2015-2017 Mapillary AB, Mapzen. See NOTICE.txt.
"""
import gzip
import math
import mmap
from pathlib import Path
import struct
import subprocess

SOURCE = 'https://s3.amazonaws.com/elevation-tiles-prod/skadi/'
SIDE = 3601
POSTING = 60
# Index 6 is level ground, one step is about 1.7 percent.
SPEED = (1.33, 1.22, 1.08, 0.97, 0.88, 0.92, 1.0, 1.1, 1.2, 1.33, 1.43, 1.57, 1.83, 2.03, 2.23, 2.5)
AVOID = (2.0, 1.0, 0.5, 0.2, 0.1, 0.0, 0.0, 0.0, 0.1, 0.3, 0.4, 0.5, 0.7, 1.0, 3.0, 5.0)
SAC = {'strolling': 1, 'hiking': 1, 'mountain_hiking': 2, 'demanding_mountain_hiking': 3,
       'alpine_hiking': 4, 'demanding_alpine_hiking': 5, 'difficult_alpine_hiking': 6}
SAC_SPEED = (1.0, 1.11, 1.25, 1.54, 2.5, 4.0, 6.67)
SAC_COST = (0.0, 0.25, 0.75, 1.25, 2.0, 2.5, 3.0)
SERVICE = {'alley': 2.0, 'driveway': 5.0}
# 30 seconds at the assumed 5.1 km/h.
STEPS = 42.5


class Heights:
    """Public one arc second elevation, loaded by whole degree when first needed."""
    def __init__(self, folder):
        self.folder = Path(folder)
        self.folder.mkdir(parents=True, exist_ok=True)
        self.tiles = {}

    def tile(self, south, west):
        name = f"{'S' if south < 0 else 'N'}{abs(south):02d}{'W' if west < 0 else 'E'}{abs(west):03d}"
        path = self.folder / (name + '.hgt')
        if not path.exists():
            packed = self.folder / (name + '.part')
            subprocess.run(['curl', '-fsS', '--proto', '=https', '--retry', '3', '-o', packed,
                            f'{SOURCE}{name[:3]}/{name}.hgt.gz'], check=True)
            with gzip.open(packed) as stream:
                data = stream.read(SIDE * SIDE * 2 + 1)
            if len(data) != SIDE * SIDE * 2:
                raise ValueError('Invalid elevation tile')
            packed.write_bytes(data)
            packed.rename(path)
        with path.open('rb') as stream:
            return mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ)

    def at(self, lon, lat):
        south, west = math.floor(lat), math.floor(lon)
        if (south, west) not in self.tiles:
            self.tiles[south, west] = self.tile(south, west)
        data = self.tiles[south, west]
        y, x = (south + 1 - lat) * (SIDE - 1), (lon - west) * (SIDE - 1)
        i, j = min(SIDE - 2, int(y)), min(SIDE - 2, int(x))
        y, x = y - i, x - j
        a, b = struct.unpack_from('>hh', data, (i * SIDE + j) * 2)
        c, d = struct.unpack_from('>hh', data, ((i + 1) * SIDE + j) * 2)
        if min(a, b, c, d) == -32768:
            return None
        return (a * (1 - x) + b * x) * (1 - y) + (c * (1 - x) + d * x) * y


def grade(heights):
    total = weights = 0
    for a, b in zip(heights, heights[1:]):
        slope = 0 if a is None or b is None else max(-10, min(15, (b - a) * 100 / POSTING))
        weight = 1 + slope / (7 if slope > 0 else 17)
        total += slope * weight
        weights += weight
    return int(total / weights * 0.6 + 6.5)


def costs(points, steps, tags, heights):
    """Cost both ways, in metres of level unrated path with the same cost."""
    meters = sum(steps)
    forward = backward = 6
    if meters >= 10:
        samples, passed, due = [], 0, 0
        for (a, b), step in zip(zip(points, points[1:]), steps):
            while step and due <= passed + step:
                part = (due - passed) / step
                samples.append(heights.at(a[0] + (b[0] - a[0]) * part, a[1] + (b[1] - a[1]) * part))
                due += POSTING
            passed += step
        samples.append(heights.at(*points[-1]))
        if {tags.get('bridge', 'no'), tags.get('tunnel', 'no')} != {'no'}:
            # The ground below a bridge or above a tunnel is not the way itself.
            first, last = samples[0], samples[-1]
            flat = None in (first, last)
            samples = [None if flat else first + (last - first) * i / (len(samples) - 1) for i in range(len(samples))]
            forward, backward = (max(4, min(8, grade(s))) for s in (samples, samples[::-1]))
        else:
            forward, backward = grade(samples), grade(samples[::-1])
    rating = SAC.get(tags.get('sac_scale'), 0)
    factor = SAC_SPEED[rating] * (SERVICE.get(tags.get('service'), 1) if tags.get('highway') == 'service' else 1)
    extra = STEPS if tags.get('highway') == 'steps' else 0
    return [meters * factor * SPEED[g] * (1 + SAC_COST[rating] + AVOID[g] / 2) + extra for g in (forward, backward)]
