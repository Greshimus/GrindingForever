"""Build or validate a closed Walking loop against an authorized offline terrain grid."""

import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np

from generate_loops import RouteGrid, connect_simple_cycle, smooth_cycle
from loop_geometry import cycle_issues, validate_literal_map_cycle


def point(value):
    if isinstance(value, dict):
        value = value['literalMapPercent']
    if len(value) != 2 or any(not math.isfinite(coordinate) or not 0 < coordinate < 100 for coordinate in value):
        raise ValueError('Expected a finite interior zone coordinate as [x, y].')
    return [round(coordinate, 6) for coordinate in value]


def load_grid(filename, metadata_path):
    metadata = json.loads(metadata_path.read_text(encoding='utf-8-sig'))
    with filename.open('rb') as stream:
        actual = hashlib.file_digest(stream, 'sha256').hexdigest()
    if metadata['gridSHA256'].lower() != actual:
        raise ValueError('Terrain grid hash does not match its metadata.')
    with np.load(filename, allow_pickle=False) as grid:
        terrain = RouteGrid(grid['classes'], grid['edge_mask'], *metadata['cellSizeNative'],
                            shore_mask=grid['shore_mask'], raw_reasons=grid['raw_reasons'])
    return terrain, metadata


def build_loop(grid, stops):
    cells = [grid.map_to_cell(*stop) for stop in stops]
    if len(set(cells)) != len(cells) or len(cells) < 3:
        raise ValueError('Provide three or more distinct stop cells in walking order.')
    if any(grid.classes[cell] not in (1, 2) for cell in cells):
        raise ValueError('All stop cells must be on modeled walking ground.')
    dense, indices = connect_simple_cycle(grid, cells, 'walking', no_water=True)
    smoothed = smooth_cycle(grid, dense, set(indices), 'walking')
    literals = dict(zip(cells, stops))
    return [point(literals.get(cell, grid.cell_to_map(cell))) for cell in smoothed]


def validate(grid, points, stops):
    if len(points) > 513 or cycle_issues(points):
        raise ValueError('Route crosses itself, retraces, fails closure, or exceeds the addon’s point limit.')
    if not {tuple(stop) for stop in stops}.issubset({tuple(vertex) for vertex in points}):
        raise ValueError('A supplied literal stop is absent from the route.')
    terrain = validate_literal_map_cycle(grid, points)
    if not terrain['passed']:
        raise ValueError('The exact route touches blocked cells or forbidden edges in the terrain model.')
    if any(grid.classes[tuple(cell)] == 3 for cell in terrain['touchedCells']):
        raise ValueError('The path touches water. This tool validates dry loops.')
    x_scale = grid.cell_width * grid.width / 100
    y_scale = grid.cell_height * grid.height / 100
    distance = sum(math.hypot((b[0] - a[0]) * x_scale, (b[1] - a[1]) * y_scale)
                   for a, b in zip(points, points[1:]))
    return {'distanceYards': round(distance, 3), 'segments': terrain['segmentsChecked'],
            'literalStops': len({tuple(stop) for stop in stops}), 'modeledWater': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('build', 'verify'))
    parser.add_argument('terrain', type=Path, help='Authorized terrain grid in NPZ format')
    parser.add_argument('metadata', type=Path, help='Matching terrain metadata in JSON format')
    parser.add_argument('route', type=Path, help='JSON holding ordered stops and, for verify, the points')
    args = parser.parse_args()
    try:
        grid, metadata = load_grid(args.terrain, args.metadata)
        route = json.loads(args.route.read_text(encoding='utf-8-sig'))
        stops = [point(value) for value in route.get('stops', [])]
        points = build_loop(grid, stops) if args.action == 'build' else [point(value) for value in route['points']]
        result = validate(grid, points, stops)
        result.update(mapID=metadata['mapID'], zone=metadata['zone'], points=points)
        print(json.dumps(result, indent=2))
    except (KeyError, OSError, ValueError) as exc:
        parser.exit(1, f'{exc}\n')


if __name__ == '__main__':
    main()
