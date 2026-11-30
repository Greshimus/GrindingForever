"""Offline 2D routing over baked cells and explicitly allowed neighbor edges."""
from __future__ import annotations

from dataclasses import dataclass
from heapq import heappop, heappush
from pathlib import Path
from time import perf_counter
import argparse
import json
import math

import numpy as np

DIRS = ((-1, 0), (-1, 1), (0, 1), (1, 1),
        (1, 0), (1, -1), (0, -1), (-1, -1))
DIR_INDEX = {offset: index for index, offset in enumerate(DIRS)}
MODE_COSTS = {
    "walk": (math.inf, 1.0, 0.95, 1.7),
    "mounted": (math.inf, 0.65, 0.60, 2.5),
    "aquatic": (math.inf, 1.0, 0.95, 0.60),
}
MODE_NOTE = (
    "Assumed relative comparison costs, not measured Forever speeds. Class 2 is "
    "a flat-ground proxy, not a verified road. Mounted water cost represents "
    "dismounting/swimming; this model does not prove a mount can cross water. "
    "Mixed shore cells use the worse of ground and water costs."
)


class NoPathError(ValueError):
    pass


@dataclass
class PathResult:
    cells: list[tuple[int, int]]
    cost: float
    expanded: int
    seconds: float


class Grid:
    def __init__(self, classes, edge_mask, cell_width, cell_height, shore_mask=None):
        self.classes = np.asarray(classes)
        self.edges = np.asarray(edge_mask)
        if self.classes.ndim != 2 or self.edges.shape != self.classes.shape:
            raise ValueError("Classes and edge_mask must share a 2D shape")
        if self.classes.dtype != np.uint8 or self.edges.dtype != np.uint8:
            raise ValueError("Classes and edge_mask must be uint8")
        if np.any(self.classes > 3):
            raise ValueError("Only classes 0, 1, 2 and 3 are supported")
        self.shore_mask = None if shore_mask is None else np.asarray(shore_mask, dtype=np.bool_)
        if self.shore_mask is not None and self.shore_mask.shape != self.classes.shape:
            raise ValueError("shore_mask must share the classes shape")
        self.height, self.width = self.classes.shape
        self.cell_width, self.cell_height = float(cell_width), float(cell_height)
        if (not all(math.isfinite(v) for v in (self.cell_width, self.cell_height))
                or min(self.cell_width, self.cell_height) <= 0):
            raise ValueError("Native cell dimensions must be positive")
        self.step_lengths = tuple(math.hypot(dc * self.cell_width,
                                            dr * self.cell_height)
                                  for dr, dc in DIRS)

    @classmethod
    def load(cls, npz_path, metadata_path):
        metadata = json.loads(Path(metadata_path).read_text(encoding="utf-8"))
        with np.load(npz_path, allow_pickle=False) as arrays:
            return cls(arrays["classes"], arrays["edge_mask"],
                       *metadata["cellSizeNative"],
                       shore_mask=arrays["shore_mask"] if "shore_mask" in arrays else None)

    def _cell_weight(self, cell, weights):
        cell_class = int(self.classes[cell])
        if cell_class == 3 and self.shore_mask is not None and self.shore_mask[cell]:
            return max(weights[1], weights[3])
        return weights[cell_class]

    def passable(self, cell):
        r, c = cell
        return (0 <= r < self.height and 0 <= c < self.width
                and self.classes[r, c] != 0)

    def _edge_allowed(self, source, target, direction):
        return (self.passable(source) and self.passable(target)
                and bool(int(self.edges[source]) & (1 << direction))
                and bool(int(self.edges[target]) & (1 << ((direction + 4) % 8))))

    def can_step(self, source, target):
        source, target = tuple(source), tuple(target)
        dr, dc = target[0] - source[0], target[1] - source[1]
        direction = DIR_INDEX.get((dr, dc))
        if direction is None or not self._edge_allowed(source, target, direction):
            return False
        if dr and dc:
            row_corner = (source[0] + dr, source[1])
            col_corner = (source[0], source[1] + dc)
            for a, b in ((source, row_corner), (source, col_corner),
                         (row_corner, target), (col_corner, target)):
                d = DIR_INDEX[(b[0] - a[0], b[1] - a[1])]
                if not self._edge_allowed(a, b, d):
                    return False
        return True

    def map_to_cell(self, x, y):
        if not (0 <= x <= 100 and 0 <= y <= 100):
            raise ValueError("Map coordinates must be within 0..100")
        return (min(self.height - 1, int(y * self.height / 100)),
                min(self.width - 1, int(x * self.width / 100)))

    def cell_to_map(self, cell):
        if not self.passable(cell):
            raise ValueError("Cannot export a blocked or out-of-bounds cell")
        r, c = cell
        return ((c + .5) * 100 / self.width, (r + .5) * 100 / self.height)

    def astar(self, start, goal, mode="walk", max_expansions=None):
        start, goal = tuple(start), tuple(goal)
        if not self.passable(start) or not self.passable(goal):
            raise NoPathError("Start or destination is blocked/outside the baked grid")
        weights = MODE_COSTS[mode]
        minimum = min(weights[1:])
        started = perf_counter()
        count = self.width * self.height
        g = np.full(count, np.inf, dtype=np.float64)
        parent = np.full(count, -1, dtype=np.int32)
        closed = np.zeros(count, dtype=np.bool_)
        start_id, goal_id = start[0] * self.width + start[1], goal[0] * self.width + goal[1]
        g[start_id] = 0

        def heuristic(r, c):
            return minimum * math.hypot((c - goal[1]) * self.cell_width,
                                         (r - goal[0]) * self.cell_height)

        heap = [(heuristic(*start), 0.0, start_id)]
        expanded = 0
        while heap:
            _, current_g, current = heappop(heap)
            if closed[current] or current_g > g[current]:
                continue
            if current == goal_id:
                cells = []
                while current != -1:
                    cells.append(divmod(int(current), self.width))
                    current = int(parent[current])
                cells.reverse()
                return PathResult(cells, float(current_g), expanded,
                                  perf_counter() - started)
            if max_expansions is not None and expanded >= max_expansions:
                raise NoPathError("Search expansion limit reached; no route certified")
            closed[current] = True
            expanded += 1
            r, c = divmod(current, self.width)
            source_weight = self._cell_weight((r, c), weights)
            for direction, (dr, dc) in enumerate(DIRS):
                target = (r + dr, c + dc)
                if not self.can_step((r, c), target):
                    continue
                target_id = target[0] * self.width + target[1]
                if closed[target_id]:
                    continue
                weight = (source_weight + self._cell_weight(target, weights)) / 2
                candidate = current_g + self.step_lengths[direction] * weight
                if candidate < g[target_id]:
                    g[target_id] = candidate
                    parent[target_id] = current
                    heappush(heap, (candidate + heuristic(*target), candidate, target_id))
        raise NoPathError("Destination is disconnected under baked cell/edge rules")

    def trace_line(self, start, end):
        """Cell-center ray traversal; exact corner contacts require clear side cells."""
        start, end = tuple(start), tuple(end)
        if not self.passable(start) or not self.passable(end):
            return None
        r, c = start
        dr, dc = end[0] - r, end[1] - c
        sr, sc = (1 if dr > 0 else -1), (1 if dc > 0 else -1)
        tr = .5 / abs(dr) if dr else math.inf
        tc = .5 / abs(dc) if dc else math.inf
        delta_r = 1 / abs(dr) if dr else math.inf
        delta_c = 1 / abs(dc) if dc else math.inf
        cells = [start]
        while (r, c) != end:
            if abs(tr - tc) < 1e-12:
                target = (r + sr, c + sc)
                tr += delta_r
                tc += delta_c
            elif tr < tc:
                target = (r + sr, c)
                tr += delta_r
            else:
                target = (r, c + sc)
                tc += delta_c
            if not self.can_step((r, c), target):
                return None
            r, c = target
            cells.append(target)
        return cells

    def path_cost(self, cells, mode="walk"):
        dense = self.validate(cells)
        weights = MODE_COSTS[mode]
        total = 0.0
        for a, b in zip(dense, dense[1:]):
            d = DIR_INDEX[(b[0] - a[0], b[1] - a[1])]
            total += self.step_lengths[d] * (self._cell_weight(a, weights)
                                             + self._cell_weight(b, weights)) / 2
        return total

    def simplify(self, cells, max_lookahead=128, required_indices=(), mode="walk"):
        cells = [tuple(cell) for cell in cells]
        self.validate(cells)
        if max_lookahead < 1:
            raise ValueError("Simplification lookahead must be positive")
        anchors = {0, len(cells) - 1, *required_indices}
        if min(anchors) < 0 or max(anchors) >= len(cells):
            raise ValueError("Required waypoint index is outside path")
        if cells[0] == cells[-1] and len(cells) > 2:
            anchors.update(int((len(cells) - 1) * ratio / 4) for ratio in (1, 2, 3))
        anchors = sorted(anchors)
        prefix = [0.0]
        for a, b in zip(cells, cells[1:]):
            prefix.append(prefix[-1] + self.path_cost([a, b], mode))

        def acceptable(i, j):
            line = self.trace_line(cells[i], cells[j])
            return (line is not None and self.path_cost(line, mode)
                    <= prefix[j] - prefix[i] + 1e-7)

        result = [cells[0]]
        for begin, end in zip(anchors, anchors[1:]):
            i = begin
            while i < end:
                candidate = min(end, i + max_lookahead)
                while candidate > i + 1 and not acceptable(i, candidate):
                    candidate -= 1
                result.append(cells[candidate])
                i = candidate
        self.validate(result)
        return result

    def validate(self, cells, require_closed=False):
        cells = [tuple(cell) for cell in cells]
        if not cells or any(not self.passable(cell) for cell in cells):
            raise ValueError("Path contains a blocked/out-of-bounds cell")
        if require_closed and (cells[0] != cells[-1] or len(set(cells)) < 3):
            raise ValueError("Export requires a closed loop with at least three distinct cells")
        traversed = [cells[0]]
        for source, target in zip(cells, cells[1:]):
            line = self.trace_line(source, target)
            if line is None:
                raise ValueError("Path crosses blocked cells, forbidden edges or a blocked corner")
            traversed.extend(line[1:])
        return traversed

    def closed_loop(self, stops, mode="walk", max_passes=8):
        stops = [tuple(cell) for cell in stops]
        if len(set(stops)) != len(stops) or len(stops) < 3:
            raise ValueError("A loop needs at least three distinct stops")
        cache = {}

        def segment(a, b):
            key = tuple(sorted((a, b)))
            if key not in cache:
                cache[key] = self.astar(*key, mode=mode)
            path = cache[key]
            return path if a == key[0] else PathResult(list(reversed(path.cells)),
                                                       path.cost, path.expanded, path.seconds)

        order = stops.copy()
        for _ in range(max_passes):
            improved = False
            for i in range(1, len(order) - 1):
                for j in range(i + 1, len(order)):
                    a, b = order[i - 1], order[i]
                    c, d = order[j], order[(j + 1) % len(order)]
                    old = segment(a, b).cost + segment(c, d).cost
                    new = segment(a, c).cost + segment(b, d).cost
                    if new + 1e-8 < old:
                        order[i:j + 1] = reversed(order[i:j + 1])
                        improved = True
            if not improved:
                break
        cells, cost, stop_indices = [], 0.0, [0]
        for a, b in zip(order, order[1:] + order[:1]):
            path = segment(a, b)
            cells.extend(path.cells if not cells else path.cells[1:])
            cost += path.cost
            stop_indices.append(len(cells) - 1)
        self.validate(cells, require_closed=True)
        return {"order": order, "cells": cells, "cost": cost,
                "astarPairs": len(cache), "stopIndices": stop_indices,
                "mode": mode, "modeNote": MODE_NOTE}

    def lua_loop(self, cells, map_id, name="Private costmap proposal"):
        self.validate(cells, require_closed=True)
        escaped = []
        for character in name:
            if character in ('"', "\\"):
                escaped.append("\\" + character)
            elif ord(character) < 32 or ord(character) == 127:
                escaped.append(f"\\{ord(character):03d}")
            else:
                escaped.append(character)
        name = '"' + "".join(escaped) + '"'
        lines = ["-- Private grid-screened proposal; native travel/harvest access untested.",
                 "return {", f"  mapID = {int(map_id)},", f"  name = {name},", "  points = {"]
        for cell in cells:
            x, y = self.cell_to_map(cell)
            lines.append(f"    {{{x:.6f}, {y:.6f}}},")
        return "\n".join(lines + ["  },", "}", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("grid", type=Path)
    parser.add_argument("metadata", type=Path)
    parser.add_argument("stops", type=Path, help="JSON list of 0..100 [x,y] stop positions")
    parser.add_argument("--mode", choices=tuple(MODE_COSTS), default="walk")
    parser.add_argument("--map-id", type=int, default=1421)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    grid = Grid.load(args.grid, args.metadata)
    stops = [grid.map_to_cell(*p) for p in json.loads(args.stops.read_text())]
    loop = grid.closed_loop(stops, mode=args.mode)
    cells = grid.simplify(loop["cells"], required_indices=loop["stopIndices"], mode=args.mode)
    args.output.write_text(grid.lua_loop(cells, args.map_id), encoding="utf-8")
    print(json.dumps({"waypoints": len(cells), "cellPathLength": len(loop["cells"]),
                      "cost": loop["cost"], "astarPairs": loop["astarPairs"],
                      "mode": args.mode, "modeNote": MODE_NOTE}))


if __name__ == "__main__":
    main()
