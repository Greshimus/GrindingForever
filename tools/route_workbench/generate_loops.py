"""Offline source-pocket circuits on a static terrain grid."""
from pathlib import Path
from heapq import heappush, heappop
from hashlib import sha256
from collections import defaultdict, deque
from array import array
import argparse
import itertools
import json
import math
import os
import sys
import time
import numpy as np

from grid_route import Grid, NoPathError, DIRS, PathResult
from loop_geometry import cycle_issues, dense_cycle_issues, shape_metrics, map_segment_supercover, validate_literal_map_cycle

PROFILES = {
    'walking': {'weights': [math.inf, 1., .97, 8.], 'waterEntryCost': 20.,
                'shortSwimPreferenceNative': 180., 'label': 'Walking'},
    'mounted': {'weights': [math.inf, .65, .63, 20.], 'waterEntryCost': 45.,
                'shortSwimPreferenceNative': None, 'label': 'Mounted'},
    'aquatic': {'weights': [math.inf, 1., .97, 4.], 'waterEntryCost': 8.,
                'shortSwimPreferenceNative': None, 'label': 'Aquatic Form'},
}
MATERIAL_IDS = (2771, 2450, 21071, 2592)
LITERAL_BRIARTHORN = (54.1, 32.7)


def write_json(path, value):
    def native(obj):
        if isinstance(obj, np.generic):
            return obj.item()
        raise TypeError(f'Unsupported JSON value: {type(obj).__name__}')
    text = json.dumps(value, indent=2, default=native, allow_nan=False) + '\n'
    temporary = path.with_suffix(path.suffix + f'.tmp-{os.getpid()}')
    temporary.write_text(text, encoding='utf-8')
    temporary.replace(path)


def unchecked_line(start, end):
    r, c = start
    dr, dc = end[0] - r, end[1] - c
    sr, sc = (1 if dr > 0 else -1), (1 if dc > 0 else -1)
    tr, tc = (.5 / abs(dr) if dr else math.inf), (.5 / abs(dc) if dc else math.inf)
    dtr, dtc = (1 / abs(dr) if dr else math.inf), (1 / abs(dc) if dc else math.inf)
    result = [(r, c)]
    while (r, c) != end:
        if abs(tr - tc) < 1e-12:
            result.extend([(r + sr, c), (r, c + sc)])
            r, c = r + sr, c + sc
            tr, tc = tr + dtr, tc + dtc
        elif tr < tc:
            r, tr = r + sr, tr + dtr
        else:
            c, tc = c + sc, tc + dtc
        result.append((r, c))
    return result


class RouteGrid(Grid):
    def __init__(self, classes, edges, width, height, shore_mask=None, raw_reasons=None):
        super().__init__(classes, edges, width, height, shore_mask)
        canonical = np.zeros_like(self.edges)
        for direction, (dr, dc) in enumerate(DIRS):
            ra, rb = max(0, -dr), min(self.height, self.height - dr)
            ca, cb = max(0, -dc), min(self.width, self.width - dc)
            a = np.s_[ra:rb, ca:cb]
            b = np.s_[ra + dr:rb + dr, ca + dc:cb + dc]
            good = ((self.edges[a] & (1 << direction)) != 0)
            good &= ((self.edges[b] & (1 << ((direction + 4) % 8))) != 0)
            good &= (self.classes[a] != 0) & (self.classes[b] != 0)
            if dr and dc:
                vd, hd = (0 if dr < 0 else 4), (2 if dc > 0 else 6)
                good &= ((self.edges[a] & (1 << vd)) != 0) & ((self.edges[a] & (1 << hd)) != 0)
                good &= ((self.edges[ra + dr:rb + dr, ca:cb] & (1 << hd)) != 0)
                good &= ((self.edges[ra:rb, ca + dc:cb + dc] & (1 << vd)) != 0)
                good &= (self.classes[ra + dr:rb + dr, ca:cb] != 0)
                good &= (self.classes[ra:rb, ca + dc:cb + dc] != 0)
            canonical[a] |= good.astype(np.uint8) << direction
        self.edges = canonical
        self.raw_reasons = raw_reasons
        self.flat_classes = self.classes.ravel()
        self.flat_edges = self.edges.ravel()
        self.offsets = tuple(dr * self.width + dc for dr, dc in DIRS)
        self.weight_cache = {}
        self.component_labels = None

    def components(self):
        if self.component_labels is not None:
            return self.component_labels
        labels = np.full(len(self.flat_classes), -1, dtype=np.int32)
        label = 0
        for seed in np.flatnonzero(self.flat_classes):
            if labels[seed] >= 0:
                continue
            labels[seed] = label
            queue = deque([int(seed)])
            while queue:
                node = queue.popleft()
                mask = int(self.flat_edges[node])
                for direction, offset in enumerate(self.offsets):
                    if mask & (1 << direction):
                        target = node + offset
                        if labels[target] < 0:
                            labels[target] = label
                            queue.append(target)
            label += 1
        self.component_labels = labels.reshape(self.classes.shape)
        return self.component_labels

    def weights(self, mode):
        if mode not in self.weight_cache:
            profile = PROFILES[mode]['weights']
            values = np.asarray(profile)[self.classes]
            if self.shore_mask is not None:
                values = np.where((self.classes == 3) & self.shore_mask,
                                  max(profile[1], profile[3]), values)
            self.weight_cache[mode] = values.ravel()
        return self.weight_cache[mode]

    def astar(self, start, goal, mode='walking', forbidden=None, no_water=False,
              max_expansions=250000):
        start, goal = tuple(start), tuple(goal)
        if not self.passable(start) or not self.passable(goal):
            raise NoPathError('Blocked route endpoint')
        weights = self.weights(mode)
        start_id, goal_id = start[0] * self.width + start[1], goal[0] * self.width + goal[1]
        denied = np.zeros(self.width * self.height, dtype=bool) if forbidden is None else forbidden.ravel().copy()
        if getattr(self, 'cycle_block_mask', None) is not None:
            denied |= ~self.cycle_block_mask.ravel()
        if no_water:
            denied |= self.flat_classes == 3
        denied[start_id] = denied[goal_id] = False
        size = len(self.flat_classes)
        score, parent = np.full(size, np.inf), np.full(size, -1, dtype=np.int32)
        closed = np.zeros(size, dtype=bool)
        minimum = min(PROFILES[mode]['weights'][1:])
        score[start_id] = 0
        started = time.perf_counter()
        heap = [(math.hypot((goal[0] - start[0]) * self.cell_height,
                            (goal[1] - start[1]) * self.cell_width) * minimum, 0., start_id)]
        expanded = 0
        while heap:
            _, cost, node = heappop(heap)
            if closed[node] or cost > score[node]:
                continue
            if node == goal_id:
                cells = []
                while node >= 0:
                    cells.append(divmod(int(node), self.width))
                    node = int(parent[node])
                cells.reverse()
                return PathResult(cells, cost, expanded, time.perf_counter() - started)
            if expanded >= max_expansions:
                raise NoPathError('Bounded 2D search exhausted; no path certified')
            closed[node] = True
            expanded += 1
            mask = int(self.flat_edges[node])
            r, c = divmod(node, self.width)
            for direction, (dr, dc) in enumerate(DIRS):
                if not mask & (1 << direction):
                    continue
                target = node + self.offsets[direction]
                if denied[target] or closed[target]:
                    continue
                if not int(self.flat_edges[target]) & (1 << ((direction + 4) % 8)):
                    continue
                if dr and dc and (denied[node + dr * self.width] or denied[node + dc]):
                    continue
                step = self.step_lengths[direction] * (weights[node] + weights[target]) / 2
                if self.flat_classes[node] != 3 and self.flat_classes[target] == 3:
                    step += PROFILES[mode]['waterEntryCost']
                candidate = cost + step
                if candidate < score[target]:
                    score[target], parent[target] = candidate, node
                    heuristic = minimum * math.hypot((r + dr - goal[0]) * self.cell_height,
                                                      (c + dc - goal[1]) * self.cell_width)
                    heappush(heap, (candidate + heuristic, candidate, target))
        raise NoPathError('No connection under strict grid clearance')

    def route_cost(self, cells, mode):
        weights = self.weights(mode)
        total = 0.
        for a, b in zip(cells, cells[1:]):
            dr, dc = b[0] - a[0], b[1] - a[1]
            total += math.hypot(dr * self.cell_height, dc * self.cell_width) * (
                weights[a[0] * self.width + a[1]] + weights[b[0] * self.width + b[1]]) / 2
            if self.classes[a] != 3 and self.classes[b] == 3:
                total += PROFILES[mode]['waterEntryCost']
        return total


def anchor_for_source(grid, point, item_id):
    anchors = source_approaches(grid, point, item_id, max_components=1)
    return anchors[0] if anchors else (None, None)


def source_approaches(grid, point, item_id, max_components=None):
    source = grid.map_to_cell(float(point['x']), float(point['y']))
    if item_id == 2450:
        if (abs(float(point['x']) - LITERAL_BRIARTHORN[0]) > 1e-6
                or abs(float(point['y']) - LITERAL_BRIARTHORN[1]) > 1e-6):
            return []
        screen = map_segment_supercover(grid, LITERAL_BRIARTHORN, LITERAL_BRIARTHORN)
        if grid.passable(source) and grid.classes[source] != 3 and screen['passed']:
            return [(source, 0.)]
        return []
    labels = grid.components()
    radius = 80. if item_id == 21071 else 45.
    ry, rx = math.ceil(radius / grid.cell_height), math.ceil(radius / grid.cell_width)
    candidates = []
    for r in range(max(0, source[0] - ry), min(grid.height, source[0] + ry + 1)):
        for c in range(max(0, source[1] - rx), min(grid.width, source[1] + rx + 1)):
            distance = math.hypot((r - source[0]) * grid.cell_height, (c - source[1]) * grid.cell_width)
            if distance <= radius and grid.classes[r, c] in (1, 2):
                candidates.append((distance, (r, c)))
    selected, components = [], set()
    for distance, candidate in sorted(candidates):
        component = int(labels[candidate])
        if component in components:
            continue
        if grid.raw_reasons is not None:
            cells = unchecked_line(candidate, source)
            # Only final source-adjacent steep cells are tolerated as a material approach.
            if any(int(grid.raw_reasons[cell]) & ~1 for cell in cells):
                continue
            if any(int(grid.raw_reasons[cell]) & 1 for cell in cells[:-3]):
                continue
        else:
            if candidate != source:
                continue
        selected.append((candidate, distance))
        components.add(component)
        if max_components is not None and len(selected) >= max_components:
            break
    return selected


def source_pockets(grid, document):
    pockets, rejected = [], []
    for material in document['materials']:
        item_id = int(material['itemID'])
        anchors = []
        for index, point in enumerate(material.get('points', [])):
            if not point.get('routingEligible', True):
                continue
            approaches = source_approaches(grid, point, item_id)
            if not approaches:
                excluded_target = item_id == 2450 and (abs(float(point['x']) - LITERAL_BRIARTHORN[0]) > 1e-6 or abs(float(point['y']) - LITERAL_BRIARTHORN[1]) > 1e-6)
                rejected.append({'itemID': item_id, 'pointIndex': index,
                                 'reason': 'Other Briarthorn record retained in sources; this test requires literal54.1,32.7.'
                                           if excluded_target else 'No supported legal approach under the selected grid'})
                continue
            for anchor, offset in approaches:
                anchors.append({'cell': anchor, 'pointIndex': index, 'offsetNative': offset,
                                'sourceID': point.get('sourceID'), 'npcID': point.get('npcID'),
                                'approachComponent': int(grid.components()[anchor]),
                                'alternativeApproachNotAdditionalSpawn': len(approaches) > 1})
        clusters = []
        for anchor in anchors:
            cell = anchor['cell']
            cluster = next((cluster for cluster in clusters
                            if any(math.hypot((cell[0] - a['cell'][0]) * grid.cell_height,
                                              (cell[1] - a['cell'][1]) * grid.cell_width) <= 75.
                                   and grid.trace_line(cell, a['cell']) is not None
                                   for a in cluster)), None)
            if cluster is None:
                clusters.append([anchor])
            else:
                cluster.append(anchor)
        for index, cluster in enumerate(clusters):
            center = np.mean([a['cell'] for a in cluster], axis=0)
            representative = min(cluster, key=lambda a: math.hypot(
                (a['cell'][0] - center[0]) * grid.cell_height,
                (a['cell'][1] - center[1]) * grid.cell_width) + 3. * a['offsetNative'])
            pockets.append({'id': f'{item_id}-{index}', 'itemID': item_id,
                            'name': material['name'], 'cell': representative['cell'],
                            'mapPercent': grid.cell_to_map(representative['cell']),
                            'sources': cluster, 'presenceRecords': len(cluster),
                            'representativeSourceID': representative['sourceID'],
                            'representativeSourcePointIndex': representative['pointIndex'],
                            'representativeOffsetNative': representative['offsetNative'],
                            'component': int(grid.components()[representative['cell']]),
                            'provisionalFishingApproach': item_id == 21071})
            if item_id == 2450:
                pockets[-1]['literalMapPercent'] = list(LITERAL_BRIARTHORN)
                pockets[-1]['mapPercent'] = list(LITERAL_BRIARTHORN)
    return pockets, rejected


def angular_order(cells, grid):
    center = np.mean(cells, axis=0)
    return sorted(cells, key=lambda p: math.atan2((p[0] - center[0]) * grid.cell_height,
                                                 (p[1] - center[1]) * grid.cell_width))


def candidate_selections(pockets, grid, count=12, required_items=MATERIAL_IDS):
    by_item = {item: [p for p in pockets if p['itemID'] == item] for item in MATERIAL_IDS}
    if any(not by_item[item] for item in required_items):
        return []
    candidates = []
    components = set(p['component'] for p in pockets)
    for component in components:
        members = {item: [p for p in by_item[item] if p['component'] == component]
                   for item in required_items}
        if any(not values for values in members.values()):
            continue
        context = [p for item in (2592, 21071) for p in members.get(item, [])]
        center = np.mean([p['cell'] for p in context or [p for values in members.values() for p in values]], axis=0)
        def distance(p):
            return math.hypot((p['cell'][0] - center[0]) * grid.cell_height,
                              (p['cell'][1] - center[1]) * grid.cell_width)
        choices = [sorted(members[item], key=lambda p: abs(distance(p) - 230.))[:8]
                   for item in required_items]
        for values in itertools.product(*choices):
            selected = list(values)
            cells = [p['cell'] for p in selected]
            if len(set(cells)) < len(required_items):
                continue
            ordered = angular_order(cells, grid)
            metrics = shape_metrics(ordered + ordered[:1], grid.cell_width, grid.cell_height)
            # Shape is a ranking preference, never a waiver of the blocked grid.
            rank = metrics['lengthNative'] * (1.3 - min(metrics['compactness'], .8))
            candidates.append((rank, selected))
    seen, result, tin_seen = set(), [], set()
    ordered_candidates = sorted(candidates, key=lambda x: x[0])
    for diverse in (True, False):
        for _, selected in ordered_candidates:
            key = tuple(sorted(tuple(p['cell']) for p in selected))
            tin = next((p['id'] for p in selected if p['itemID'] == 2771), str(key))
            if key in seen or (diverse and tin in tin_seen):
                continue
            seen.add(key)
            tin_seen.add(tin)
            result.append(selected)
            if len(result) >= count:
                return result
    return result


def component_coverage(pockets):
    components = defaultdict(lambda: defaultdict(int))
    for pocket in pockets:
        components[pocket['component']][pocket['itemID']] += 1
    return [{'component': component, 'materialIDs': sorted(counts),
             'pocketCounts': dict(counts)}
            for component, counts in sorted(components.items(), key=lambda row: -len(row[1]))]


def all_four_cycle_block(grid, pockets):
    """Necessary vertex-biconnectivity gate; final geometric cycle checks remain mandatory."""
    started = time.perf_counter()
    coverage = component_coverage(pockets)
    common = [row['component'] for row in coverage if len(row['materialIDs']) == 4]
    proof = {'allLocalComponentsConsidered': True, 'sourceApproachRadiiNative': {'ordinary': 45., 'fish': 80.},
             'componentsSupportingAllFour': common, 'necessaryGraphConditionOnly': True,
             'basis': 'Qualified pocket representative cells; this does not prove or disprove every conceivable interaction position.'}
    if not common:
        return dict(proof, passed=False, reason='No shared approach component', seconds=time.perf_counter() - started), []
    size = grid.width * grid.height
    labels = grid.components().ravel()
    discovery, low, parent = (np.full(size, -1, dtype=np.int32) for _ in range(3))
    clock, block_count, largest_material_count = 0, 0, 0
    bit_for_item = {item: 1 << index for index, item in enumerate(MATERIAL_IDS)}
    node_bits = defaultdict(int)
    for pocket in pockets:
        node = pocket['cell'][0] * grid.width + pocket['cell'][1]
        node_bits[node] |= bit_for_item[pocket['itemID']]
    for component in common:
        seed = next(p['cell'][0] * grid.width + p['cell'][1] for p in pockets if p['component'] == component)
        stack, directions = [int(seed)], [0]
        edges = array('q')
        discovery[seed] = low[seed] = clock
        clock += 1
        while stack:
            node = stack[-1]
            direction = directions[-1]
            if direction < 8:
                directions[-1] += 1
                if not int(grid.flat_edges[node]) & (1 << direction):
                    continue
                target = node + grid.offsets[direction]
                if labels[target] != component:
                    continue
                if discovery[target] < 0:
                    parent[target] = node
                    edges.append(node * size + target)
                    discovery[target] = low[target] = clock
                    clock += 1
                    stack.append(int(target))
                    directions.append(0)
                elif target != parent[node] and discovery[target] < discovery[node]:
                    low[node] = min(low[node], discovery[target])
                    edges.append(node * size + target)
            else:
                stack.pop()
                directions.pop()
                ancestor = int(parent[node])
                if ancestor < 0:
                    continue
                low[ancestor] = min(low[ancestor], low[node])
                if low[node] >= discovery[ancestor]:
                    nodes, mask, edge_count = set(), 0, 0
                    while edges:
                        a, b = divmod(edges.pop(), size)
                        nodes.add(a)
                        nodes.add(b)
                        mask |= node_bits.get(a, 0) | node_bits.get(b, 0)
                        edge_count += 1
                        if a == ancestor and b == node:
                            break
                    block_count += 1
                    largest_material_count = max(largest_material_count, mask.bit_count())
                    if mask == 15 and len(nodes) >= 3:
                        eligible = [p for p in pockets if p['cell'][0] * grid.width + p['cell'][1] in nodes]
                        grid.cycle_block_mask = np.zeros(size, dtype=bool)
                        grid.cycle_block_mask[list(nodes)] = True
                        grid.cycle_block_mask = grid.cycle_block_mask.reshape(grid.classes.shape)
                        proof.update(passed=True, component=component, qualifyingBlockNodes=len(nodes),
                                     qualifyingBlockEdges=edge_count, examinedBlocks=block_count,
                                     qualifyingPocketIDs=[p['id'] for p in eligible],
                                     seconds=time.perf_counter() - started)
                        return proof, eligible
    proof.update(passed=False, reason='No examined vertex-biconnected block contains all four qualified pocket types',
                 examinedBlocks=block_count, largestMaterialCountInBlock=largest_material_count,
                 seconds=time.perf_counter() - started)
    return proof, []


def two_opt_order(grid, cells, mode, cache):
    order = angular_order(cells, grid)
    def cost(a, b):
        key = tuple(sorted((a, b)))
        if key not in cache:
            cache[key] = grid.astar(*key, mode=mode)
        return cache[key].cost
    for _ in range(3):
        changed = False
        for i in range(1, len(order) - 1):
            for j in range(i + 1, len(order)):
                a, b, c, d = order[i - 1], order[i], order[j], order[(j + 1) % len(order)]
                if cost(a, c) + cost(b, d) + 1e-7 < cost(a, b) + cost(c, d):
                    order[i:j + 1] = reversed(order[i:j + 1])
                    changed = True
        if not changed:
            break
    return order


def max_swim_run(grid, cells):
    if not cells:
        return 0.
    start = next((i for i, cell in enumerate(cells[:-1]) if grid.classes[cell] != 3), 0)
    cycle = cells[start:-1] + cells[:start] + [cells[start]]
    maximum = run = 0.
    for a, b in zip(cycle, cycle[1:]):
        if grid.classes[a] == 3 or grid.classes[b] == 3:
            run += math.hypot((b[0] - a[0]) * grid.cell_height,
                              (b[1] - a[1]) * grid.cell_width)
            maximum = max(maximum, run)
        else:
            run = 0.
    return maximum


def connect_simple_cycle(grid, order, mode, no_water=False):
    path, stop_indices = [], [0]
    for i, (a, b) in enumerate(zip(order, order[1:] + order[:1])):
        forbidden = np.zeros(grid.classes.shape, dtype=bool)
        for cell in path[:-1]:
            forbidden[cell] = True
        for future in order[i + 2:]:
            forbidden[future] = True
        if i < len(order) - 1:
            forbidden[order[0]] = bool(path)
        segment = grid.astar(a, b, mode=mode, forbidden=forbidden, no_water=no_water)
        path.extend(segment.cells if not path else segment.cells[1:])
        stop_indices.append(len(path) - 1)
    grid.validate(path, require_closed=True)
    if dense_cycle_issues(path):
        raise NoPathError('Candidate retraces or crosses its own grid path')
    return path, stop_indices


def guide_orders(grid, source_order, mode):
    component = int(grid.components()[source_order[0]])
    scaled = np.asarray(source_order, dtype=float) * [grid.cell_height, grid.cell_width]
    low, high = scaled.min(axis=0), scaled.max(axis=0)
    center = (low + high) / 2
    choices = []
    for margin in (40., 80., 120.):
        radii = (high - low) / 2 + margin
        for offset in (0., math.pi / 8):
            guides = []
            for angle in np.arange(8) * math.pi / 4 + offset:
                desired = center + radii * [math.sin(angle), math.cos(angle)]
                r0, c0 = desired / [grid.cell_height, grid.cell_width]
                radius = 60.
                rlo, rhi = max(0, math.floor(r0 - radius / grid.cell_height)), min(grid.height, math.ceil(r0 + radius / grid.cell_height) + 1)
                clo, chi = max(0, math.floor(c0 - radius / grid.cell_width)), min(grid.width, math.ceil(c0 + radius / grid.cell_width) + 1)
                if rlo >= rhi or clo >= chi:
                    continue
                rr, cc = np.mgrid[rlo:rhi, clo:chi]
                valid = grid.components()[rlo:rhi, clo:chi] == component
                if getattr(grid, 'cycle_block_mask', None) is not None:
                    valid &= grid.cycle_block_mask[rlo:rhi, clo:chi]
                distances = np.hypot((rr - r0) * grid.cell_height, (cc - c0) * grid.cell_width)
                valid &= distances <= radius
                if not np.any(valid):
                    continue
                dry = valid & (grid.classes[rlo:rhi, clo:chi] != 3)
                # Even aquatic proposals prefer a legal land guide; water guides are a last resort.
                preferred = dry if np.any(dry) else valid
                cost = np.where(preferred, distances, np.inf)
                index = np.unravel_index(np.argmin(cost), cost.shape)
                candidate = int(rr[index]), int(cc[index])
                if candidate not in source_order and candidate not in guides:
                    if all(math.hypot((candidate[0] - p[0]) * grid.cell_height,
                                      (candidate[1] - p[1]) * grid.cell_width) >= 12.
                           for p in source_order):
                        guides.append(candidate)
            if len(guides) >= 4:
                order = angular_order([*source_order, *guides], grid)
                choices.append((order, guides, margin, offset))
    return choices


def parallel_return_run(grid, dense, threshold=20., arc_gap=60., require_clear_crossing=False):
    cells = np.asarray(dense[:-1], dtype=float)
    if len(cells) < 8:
        return 0.
    points = cells * [grid.cell_height, grid.cell_width]
    n = len(points)
    segment_lengths = np.linalg.norm(np.roll(points, -1, axis=0) - points, axis=1)
    prefix = np.concatenate(([0.], np.cumsum(segment_lengths)))
    perimeter = prefix[-1]
    tangent = np.roll(points, -3, axis=0) - np.roll(points, 3, axis=0)
    tangent /= np.maximum(np.linalg.norm(tangent, axis=1), 1e-8)[:, None]
    buckets = defaultdict(list)
    for i, point in enumerate(points):
        buckets[tuple(np.floor(point / threshold).astype(int))].append(i)
    close = np.zeros(n, dtype=bool)
    for i, point in enumerate(points):
        key = np.floor(point / threshold).astype(int)
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                for j in buckets.get((key[0] + dr, key[1] + dc), []):
                    separation = abs(prefix[i] - prefix[j])
                    if min(separation, perimeter - separation) < arc_gap:
                        continue
                    if np.dot(tangent[i], tangent[j]) < -.75 and np.linalg.norm(point - points[j]) < threshold:
                        if require_clear_crossing and grid.trace_line(tuple(map(int, cells[i])), tuple(map(int, cells[j]))) is None:
                            continue
                        close[i] = True
                        break
                if close[i]:
                    break
            if close[i]:
                break
    if not np.any(close):
        return 0.
    first_clear = next((i for i, v in enumerate(close) if not v), 0)
    maximum = run = 0.
    for shift in range(n):
        i = (first_clear + shift) % n
        run = run + segment_lengths[i] if close[i] else 0.
        maximum = max(maximum, run)
    return maximum


def smooth_cycle(grid, dense, stop_indices, mode):
    anchors = sorted(set([0, len(dense) - 1, *stop_indices]))
    prefix = [0.]
    for a, b in zip(dense, dense[1:]):
        prefix.append(prefix[-1] + grid.route_cost([a, b], mode))
    points = dense.copy()
    for lookahead in (128, 64, 24, 8, 1):
        proposal = [dense[0]]
        for begin, end in zip(anchors, anchors[1:]):
            i = begin
            while i < end:
                j = min(end, i + lookahead)
                while j > i + 1:
                    direct = grid.trace_line(dense[i], dense[j])
                    if direct is not None and grid.route_cost(direct, mode) <= (prefix[j] - prefix[i]) * 1.025 + 1e-6:
                        break
                    j -= 1
                proposal.append(dense[j])
                i = j
        if not cycle_issues(proposal):
            validated = grid.validate(proposal, require_closed=True)
            if not dense_cycle_issues(validated):
                points = proposal
                break
    required = {dense[i] for i in stop_indices}
    for _ in range(2):
        index = 1
        while index < len(points) - 1:
            a, b, c = points[index - 1:index + 2]
            if b in required:
                index += 1
                continue
            u = np.array(b, dtype=float) - a
            v = np.array(c, dtype=float) - b
            denominator = np.linalg.norm(u) * np.linalg.norm(v)
            angle = math.degrees(math.acos(float(np.clip(np.dot(u, v) / denominator, -1, 1)))) if denominator else 0
            if angle < 40.:
                index += 1
                continue
            first = tuple(map(int, np.rint(np.array(b) - u * min(.25, 4. / max(np.linalg.norm(u), 1)))))
            second = tuple(map(int, np.rint(np.array(b) + v * min(.25, 4. / max(np.linalg.norm(v), 1)))))
            if first in (a, b, c) or second in (a, b, c) or first == second:
                index += 1
                continue
            replacement = points[:index] + [first, second] + points[index + 1:]
            try:
                candidate_dense = grid.validate(replacement, require_closed=True)
                old_local = grid.validate([a, b, c])
                new_local = grid.validate([a, first, second, c])
            except ValueError:
                index += 1
                continue
            if (not cycle_issues(replacement) and not dense_cycle_issues(candidate_dense)
                    and grid.route_cost(new_local, mode) <= grid.route_cost(old_local, mode) * 1.06 + 1e-6):
                points = replacement
                index += 2
            else:
                index += 1
    grid.validate(points, require_closed=True)
    if cycle_issues(points) or dense_cycle_issues(grid.validate(points)):
        raise NoPathError('Turn smoothing failed simple-cycle checks')
    return points


def literal_export_points(grid, waypoints, selected):
    points = [list(grid.cell_to_map(cell)) for cell in waypoints]
    briar = next((pocket for pocket in selected if pocket['itemID'] == 2450), None)
    if briar is None:
        return points, None, validate_literal_map_cycle(grid, points)
    cell = tuple(briar['cell'])
    indices = [index for index, point in enumerate(waypoints) if tuple(point) == cell]
    if not indices:
        raise ValueError('The literal Briarthorn stop is missing from the circuit')
    for index in indices:
        points[index] = list(LITERAL_BRIARTHORN)
    validation = validate_literal_map_cycle(grid, points)
    boundary = map_segment_supercover(grid, LITERAL_BRIARTHORN, LITERAL_BRIARTHORN)
    proof = {'recordMapPercent': list(LITERAL_BRIARTHORN), 'graphCell': list(cell),
             'serializedWaypointIndices': indices, 'serializedMapPercent': list(LITERAL_BRIARTHORN),
             'boundaryTouchedCells': boundary['touchedCells'], 'boundaryCellsAndEdgesLegal': boundary['passed'],
             'sourceApproachOffsetNative': 0., 'sourcePointIndices': [p['pointIndex'] for p in briar['sources']],
             'exactRecordedCoordinateIncluded': True, 'nativeHarvestVerified': False,
             'meaning': 'The exact database coordinate is on the screened polyline; live spawn and interaction are not verified.'}
    return points, proof, validation


def run_mode(grid, pockets, mode, limit=10, seconds_budget=180., require_full_coverage=False, dry_only=False):
    started = time.perf_counter()
    attempts, results, cache = [], [], {}
    coverage = component_coverage(pockets)
    common = next((row for row in coverage if len(row['materialIDs']) == 4), None)
    if require_full_coverage and common is None:
        return {'mode': mode, 'status': 'no_qualified_loop', 'attempts': [],
                'componentCoverage': coverage, 'requestedMaterialIDs': list(MATERIAL_IDS),
                'materialIDs': [], 'missingMaterialIDs': list(MATERIAL_IDS),
                'reason': 'The reviewed full-four cycle condition is not met; no partial route is exported as all-four.',
                'seconds': time.perf_counter() - started}
    required_items = MATERIAL_IDS if common else tuple(coverage[0]['materialIDs']) if coverage else ()
    if len(required_items) < 3:
        return {'mode': mode, 'status': 'no_qualified_loop', 'attempts': [],
                'componentCoverage': coverage, 'seconds': time.perf_counter() - started,
                'reason': 'No connected component contains three requested material approach types.'}
    for selected in candidate_selections(pockets, grid, count=limit, required_items=required_items):
        if time.perf_counter() - started > seconds_budget:
            break
        try:
            source_order = two_opt_order(grid, [p['cell'] for p in selected], mode, cache)
        except NoPathError as exc:
            attempts.append({'pockets': [p['id'] for p in selected], 'status': 'pair_search_failed', 'reason': str(exc)})
            continue
        variants = guide_orders(grid, source_order, mode) + [(source_order, [], 0., 0.)]
        if dry_only:
            variants = [(source_order, [], 0., 0.)] + guide_orders(grid, source_order, mode)
        for order, guides, margin, angle_offset in variants:
            if time.perf_counter() - started > seconds_budget:
                break
            variant_succeeded = False
            for reverse, rotation in ((False, 0), (True, 0), (False, len(order) // 2)):
                if time.perf_counter() - started > seconds_budget:
                    break
                oriented = order[::-1] if reverse else order
                rotated = oriented[rotation:] + oriented[:rotation]
                try:
                    dense, stop_indices = connect_simple_cycle(grid, rotated, mode)
                    points = smooth_cycle(grid, dense, stop_indices, mode)
                    final_dense = grid.validate(points, require_closed=True)
                    map_points, literal_proof, literal_validation = literal_export_points(grid, points, selected)
                    literal_cells = [(p[1] * grid.height / 100., p[0] * grid.width / 100.) for p in map_points]
                    metrics = shape_metrics(literal_cells, grid.cell_width, grid.cell_height)
                    raw_return_run = parallel_return_run(grid, final_dense)
                    return_run = parallel_return_run(grid, final_dense, require_clear_crossing=True)
                    metrics['parallelReturnRunWithin20Native'] = raw_return_run
                    metrics['unobstructedParallelReturnRunWithin20Native'] = return_run
                    metrics['unobstructedParallelReturnFractionOfLength'] = return_run / metrics['lengthNative']
                    shape_needs_review = metrics['compactness'] < .25 or (return_run > 40. and return_run > .05 * metrics['lengthNative'])
                    if shape_needs_review and not dry_only:
                        attempts.append({'pockets': [p['id'] for p in selected],
                                         'status': 'shape_failed', 'metrics': metrics,
                                         'guideMarginNative': margin,
                                         'reason': 'Thin/parallel-return circuit does not meet the reviewed round-loop target.'})
                        continue
                    maximum_swim = max_swim_run(grid, final_dense)
                    preference = PROFILES[mode].get('shortSwimPreferenceNative')
                    status = 'qualified' if len(required_items) == 4 else 'qualified_partial'
                    profile_metadata = dict(PROFILES[mode], weights=[None, *PROFILES[mode]['weights'][1:]],
                                            blockedClassMeaning='Hard wall; cost cannot override class 0')
                    result = {'mode': mode, 'profile': profile_metadata, 'status': status,
                              'selectedPockets': selected, 'cells': final_dense,
                              'waypointCells': points, 'pointsMapPercent': map_points,
                              'literalBriarthornStop': literal_proof, 'literalPolylineValidation': literal_validation,
                              'shapeReviewRequired': shape_needs_review,
                              'materialIDs': sorted(p['itemID'] for p in selected),
                              'requestedMaterialIDs': list(MATERIAL_IDS),
                              'missingMaterialIDs': sorted(set(MATERIAL_IDS) - set(required_items)),
                              'componentCoverage': coverage,
                              'terrainGuideMapPercent': [grid.cell_to_map(c) for c in guides],
                              'guideMarginNative': margin, 'sourceOrderTwoOptApplied': True,
                              'guideRole': 'Traversable circuit-shape anchors, not additional resource spawns.',
                              'maximumContinuousSwimNative': maximum_swim,
                              'shortSwimPreferenceMet': preference is None or maximum_swim <= preference,
                              'warnings': ['The connected alternative requires a longer swim than the walking profile prefers.']
                                          if preference is not None and maximum_swim > preference else [],
                              'cost': grid.route_cost(final_dense, mode),
                              'geometryIssues': [], 'metrics': metrics}
                    result['dryRoute'] = not any(grid.classes[cell] == 3 for cell in final_dense)
                    result['waterTravelNativeCellEstimate'] = sum(
                        math.hypot((b[0] - a[0]) * grid.cell_height, (b[1] - a[1]) * grid.cell_width)
                        for a, b in zip(final_dense, final_dense[1:]) if grid.classes[a] == 3 or grid.classes[b] == 3)
                    if shape_needs_review:
                        result['warnings'].append('A legal land-only cycle is preferred over adding swimming for a rounder appearance; the narrow/irregular shape requires review.')
                    result['requiresDismountAndSwimming'] = mode == 'mounted' and maximum_swim > 0.
                    if result['requiresDismountAndSwimming']:
                        result['warnings'].append('Water remains necessary in this mounted-cost proposal; dismounting and swimming are required.')
                    if raw_return_run > 40.:
                        result['warnings'].append(f'Nearby opposite-running woodland/shore corridors persist for about {raw_return_run:.0f} native units; inspect the preview. Actual blocked terrain between legs is distinguished from an open-space retrace.')
                    if return_run > 40.:
                        result['warnings'].append(f'A localized open-space return section is {return_run:.0f} native units ({100 * return_run / metrics["lengthNative"]:.1f}% of this broad circuit); retained only as a review proposal.')
                    results.append(result)
                    variant_succeeded = True
                    break
                except (NoPathError, ValueError) as exc:
                    attempts.append({'pockets': [p['id'] for p in selected], 'status': 'cycle_failed',
                                     'guideMarginNative': margin, 'reason': str(exc)})
            if variant_succeeded:
                break
        if len(results) >= 3:
            break
    if not results:
        return {'mode': mode, 'status': 'no_qualified_loop', 'attempts': attempts,
                'componentCoverage': coverage, 'requestedMaterialIDs': list(MATERIAL_IDS),
                'missingMaterialIDs': sorted(set(MATERIAL_IDS) - set(required_items)),
                'seconds': time.perf_counter() - started,
                'reason': 'No strict-grid simple circuit met the roundness and separated-return gates.'}
    def rank(result):
        preference = PROFILES[mode].get('shortSwimPreferenceNative')
        water_penalty = max(0., result['maximumContinuousSwimNative'] - preference) * 2 if preference is not None else 0.
        return result['cost'] * (1.15 - min(.8, result['metrics']['compactness'])) + water_penalty
    best = min(results, key=rank)
    best.update(attempts=attempts, seconds=time.perf_counter() - started)
    return best
