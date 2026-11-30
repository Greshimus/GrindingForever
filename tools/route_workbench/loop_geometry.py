"""Simple-cycle checks for offline grid-planned routes."""
from collections import defaultdict
import math


def orientation(a, b, c):
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def on_segment(a, b, p, epsilon=1e-8):
    return (abs(orientation(a, b, p)) <= epsilon
            and min(a[0], b[0]) - epsilon <= p[0] <= max(a[0], b[0]) + epsilon
            and min(a[1], b[1]) - epsilon <= p[1] <= max(a[1], b[1]) + epsilon)


def intersections(a, b, c, d, epsilon=1e-8):
    oa, ob = orientation(a, b, c), orientation(a, b, d)
    oc, od = orientation(c, d, a), orientation(c, d, b)
    if oa * ob < -epsilon and oc * od < -epsilon:
        return 'crossing'
    if any((on_segment(a, b, p, epsilon) for p in (c, d))) or any(
            on_segment(c, d, p, epsilon) for p in (a, b)):
        if all(abs(v) <= epsilon for v in (oa, ob, oc, od)):
            axis = 0 if abs(b[0] - a[0]) >= abs(b[1] - a[1]) else 1
            overlap = min(max(a[axis], b[axis]), max(c[axis], d[axis])) - max(
                min(a[axis], b[axis]), min(c[axis], d[axis]))
            return 'overlap' if overlap > epsilon else 'touch'
        return 'touch'
    return None


def cycle_issues(points, bucket_size=16., max_issues=12):
    points = [tuple(p) for p in points]
    if len(points) < 4 or points[0] != points[-1]:
        return [{'kind': 'not_closed'}]
    issues, vertices = [], {}
    for i, point in enumerate(points[:-1]):
        if point in vertices:
            issues.append({'kind': 'repeated_vertex', 'at': i, 'prior': vertices[point]})
        vertices[point] = i
    segments = list(zip(points, points[1:]))
    buckets = defaultdict(list)
    checked = set()
    for i, (a, b) in enumerate(segments):
        if a == b:
            issues.append({'kind': 'zero_length', 'at': i})
        low = [math.floor(min(a[k], b[k]) / bucket_size) for k in (0, 1)]
        high = [math.floor(max(a[k], b[k]) / bucket_size) for k in (0, 1)]
        for x in range(low[0], high[0] + 1):
            for y in range(low[1], high[1] + 1):
                key = x, y
                for j in buckets[key]:
                    if (j, i) in checked:
                        continue
                    checked.add((j, i))
                    adjacent = i == j + 1 or (j == 0 and i == len(segments) - 1)
                    kind = intersections(*segments[j], a, b)
                    if kind and (not adjacent or kind == 'overlap'):
                        issues.append({'kind': kind, 'segments': [j, i]})
                        if len(issues) >= max_issues:
                            return issues
                buckets[key].append(i)
    return issues[:max_issues]


def dense_cycle_issues(cells):
    cells = [tuple(c) for c in cells]
    if len(cells) < 4 or cells[0] != cells[-1]:
        return [{'kind': 'not_closed'}]
    seen, diagonals = set(), set()
    for a, b in zip(cells, cells[1:]):
        if a in seen:
            return [{'kind': 'repeated_cell', 'cell': a}]
        seen.add(a)
        dr, dc = b[0] - a[0], b[1] - a[1]
        if not (abs(dr) <= 1 and abs(dc) <= 1) or not (dr or dc):
            return [{'kind': 'not_dense', 'edge': [a, b]}]
        if dr and dc:
            key = a[0] + b[0], a[1] + b[1]
            if key in diagonals:
                return [{'kind': 'diagonal_crossing', 'midpoint_twice': key}]
            diagonals.add(key)
    return []


def shape_metrics(points, cell_width=1., cell_height=1.):
    xy = [(p[1] * cell_width, p[0] * cell_height) for p in points]
    length = sum(math.dist(a, b) for a, b in zip(xy, xy[1:]))
    area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(xy, xy[1:]))) / 2
    turn_sum = 0.
    for a, b, c in zip(xy, xy[1:], xy[2:]):
        u, v = (b[0] - a[0], b[1] - a[1]), (c[0] - b[0], c[1] - b[1])
        den = math.hypot(*u) * math.hypot(*v)
        if den:
            turn_sum += math.degrees(math.acos(max(-1., min(1., sum(x * y for x, y in zip(u, v)) / den))))
    return {'lengthNative': length, 'areaNativeSquared': area,
            'compactness': 4 * math.pi * area / length ** 2 if length else 0.,
            'turnDegrees': turn_sum}


def map_segment_supercover(grid, a, b):
    """Check a literal map segment, including both sides of exact cell boundaries."""
    x0, y0 = a[0] * grid.width / 100., a[1] * grid.height / 100.
    x1, y1 = b[0] * grid.width / 100., b[1] * grid.height / 100.
    dx, dy = x1 - x0, y1 - y0
    times = [0., 1.]
    for start, delta, finish in ((x0, dx, x1), (y0, dy, y1)):
        if abs(delta) > 1e-14:
            for integer in range(math.ceil(min(start, finish)), math.floor(max(start, finish)) + 1):
                t = (integer - start) / delta
                if 1e-12 < t < 1. - 1e-12:
                    times.append(t)
    times = sorted(set(round(t, 12) for t in times))
    samples = sorted(set(times + [(a + b) / 2 for a, b in zip(times, times[1:])]))
    touched, bad, illegal = set(), set(), set()
    def incident(value):
        nearest = round(value)
        return (nearest - 1, nearest) if abs(value - nearest) < 1e-8 else (math.floor(value),)
    for t in samples:
        cells = {(r, c) for r in incident(y0 + dy * t) for c in incident(x0 + dx * t)}
        touched.update(cells)
        for cell in cells:
            if not grid.passable(cell):
                bad.add(cell)
        if any(cell in bad for cell in cells):
            continue
        for cell in cells:
            for neighbor in cells:
                if cell != neighbor and abs(cell[0] - neighbor[0]) <= 1 and abs(cell[1] - neighbor[1]) <= 1:
                    if not grid.can_step(cell, neighbor):
                        illegal.add(tuple(sorted((cell, neighbor))))
    return {'passed': not bad and not illegal,
            'touchedCells': sorted(touched), 'blockedCells': sorted(bad),
            'forbiddenEdges': sorted(illegal)}


def validate_literal_map_cycle(grid, points):
    points = [tuple(point) for point in points]
    if len(points) < 4 or points[0] != points[-1] or cycle_issues(points):
        raise ValueError('Literal map polyline is not a simple closed cycle')
    touched = set()
    for index, (a, b) in enumerate(zip(points, points[1:])):
        result = map_segment_supercover(grid, a, b)
        if not result['passed']:
            raise ValueError(f'Literal segment {index} touches blocked cells or forbidden edges: {result}')
        touched.update(result['touchedCells'])
    return {'passed': True, 'segmentsChecked': len(points) - 1,
            'uniqueTouchedCells': len(touched), 'touchedCells': sorted(touched),
            'method': 'Continuous 0..100 polyline closed-cell supercover, including endpoint/boundary corner cells and their legal edges.'}
