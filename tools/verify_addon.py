"""Check the Grinding Forever package, and optionally run Lua 5.1 checks."""

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re


MANIFEST = 'PACKAGE-MANIFEST.json'
ROUTE_PACK = re.compile(rb'RegisterPackedZone\((\d+), "([A-Za-z0-9|:.,]+)"\)')


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def overlay_files(root):
    names = set()
    for path in root.rglob('*'):
        require(not path.is_symlink() and not getattr(path, 'is_junction', lambda: False)(),
                f'Redirected package path: {path.name}')
        if path.is_file():
            names.add(path.relative_to(root).as_posix())
    return names


def package_member(root, name):
    relative = PurePosixPath(name)
    require(not relative.is_absolute() and str(relative) == name and '..' not in relative.parts
            and not any(':' in part or '\\' in part for part in relative.parts),
            f'Invalid package member: {name}')
    return root.joinpath(*relative.parts)


def sha256(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def verify_manifest(addon):
    manifest = json.loads((addon / MANIFEST).read_text(encoding='utf-8-sig'))
    files = manifest['Files']
    existing = overlay_files(addon)
    expected = set(files) | {MANIFEST}
    require(existing == expected, f'Missing: {sorted(expected - existing)}. Unexpected: {sorted(existing - expected)}.')
    for name, row in files.items():
        path = package_member(addon, name)
        require(path.stat().st_size == row['Bytes'] and sha256(path) == row['SHA256'].lower(),
                f'Package fingerprint mismatch: {name}')
    return manifest


def load_order(addon, manifest):
    entries = []
    for raw in (addon / 'GrindingForever.toc').read_text(encoding='utf-8-sig').splitlines():
        name = raw.strip().replace('\\', '/')
        if not name or name.startswith('#'):
            continue
        require(name in manifest['Files'], f'TOC member missing from manifest: {name}')
        require(name not in entries, f'TOC member loaded twice: {name}')
        entries.append(name)
    packs = [name for name in entries if name.startswith('Data/Routes/Zone')]
    require(packs and entries.index('Data/RouteIndex.lua') < entries.index(packs[0]),
            'Route index must load before zone packs')
    require(entries.index(packs[-1]) < entries.index('CompiledRoutes.lua'),
            'Register the route packs before loading the compiled chooser')
    return entries, packs


def verify_route_pack(path):
    match = ROUTE_PACK.search(path.read_bytes())
    require(match is not None, f'Packed zone wrapper missing: {path.name}')
    map_id = int(match[1])
    require(path.stem == f'Zone{map_id}', f'Packed zone ID differs from its filename: {path.name}')
    header, body = match[2].split(b'|', 1)
    version, *sizes = header.split(b':')
    require(version == b'GF2' and len(sizes) == 4, f'Unexpected pack header: {path.name}')
    route_bytes, alias_bytes, route_count, alias_count = (int(value, 36) for value in sizes)
    geometry, aliases = body[:route_bytes], body[route_bytes:]
    require(len(aliases) == alias_bytes and all(part.startswith(b'|') and part.endswith(b'|')
            for part in (geometry, aliases)), f'Packed sections have incorrect lengths: {path.name}')
    geometry_rows = [r for r in geometry.strip(b'|').split(b'|') if r]
    alias_rows = [r for r in aliases.strip(b'|').split(b'|') if r]
    require(len(geometry_rows) == route_count and len(alias_rows) == alias_count,
            f'GF2 row count mismatch: {path.name}')
    route_ids = {int(row.split(b':', 1)[0][1:], 36) for row in geometry_rows}
    require(route_ids == set(range(1, route_count + 1)) and all(r.startswith(b'R') for r in geometry_rows),
            f'GF2 route IDs are invalid: {path.name}')
    keys = set()
    walking = 0
    for row in alias_rows:
        key, profile, route, flags, _ = row.split(b':')
        require(key.startswith(b'L') and profile in (b'w', b'm', b'a') and (key, profile) not in keys
                and int(route, 36) in route_ids and 0 <= int(flags, 36) <= 63,
                f'Invalid GF2 selection record: {path.name}')
        keys.add((key, profile))
        walking += profile == b'w'
    return map_id, walking


def lua_checks(addon, entries, packs, requested_routes):
    try:
        from lupa.lua51 import LuaRuntime
    except ImportError as exc:
        raise ValueError('Install lupa to use --lua or --route. The verifier needs its Lua 5.1 module.') from exc
    lua = LuaRuntime(unpack_returned_tuples=True)
    compile_chunk = lua.eval('function(source, name) assert(loadstring(source, name)) end')
    for name in entries:
        if name.endswith('.lua'):
            compile_chunk((addon / name).read_text(encoding='utf-8-sig'), '@' + name)
    for name in ['Data/RouteIndex.lua', *packs, 'Data/RouteSkills.lua']:
        lua.execute((addon / name).read_text(encoding='utf-8-sig'))
    registry = lua.globals().GrindingForeverRouteRuntime
    require(len(registry.GetRegisteredZoneIDs()) == len(packs), 'Lua registry lost a zone during load')
    reports = []
    for map_id, items in requested_routes:
        selection = lua.table_from(items)
        points, metadata = registry.Resolve(map_id, selection, 'walk')
        require(points is not None, f'No exact Walking route for {items} in map {map_id}: {metadata}')
        coords = [[point[1], point[2]] for point in points.values()]
        require(coords[0] == coords[-1] and all(a != b for a, b in zip(coords, coords[1:])),
                f'Invalid closed path in map {map_id}')
        reports.append({'mapID': map_id, 'items': items, 'routeID': metadata['route_id'],
                        'distanceYards': round(metadata['total_units'], 3), 'waterPercent': metadata['water_pct'],
                        'points': coords})
    return reports


def parse_route(raw):
    try:
        zone, items = raw.split(':', 1)
        map_id = int(zone)
        item_ids = sorted({int(value) for value in items.split(',')})
        require(map_id > 0 and 1 <= len(item_ids) <= 4 and item_ids[0] > 0, 'Invalid route query')
        return map_id, item_ids
    except ValueError as exc:
        raise argparse.ArgumentTypeError('Use MAP:ITEM[,ITEM] with positive numeric IDs') from exc


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('addon', nargs='?', type=Path, default=Path(__file__).resolve().parents[1] / 'GrindingForever')
    parser.add_argument('--lua', action='store_true', help='Compile all TOC Lua and register the route packs in Lua 5.1')
    parser.add_argument('--route', action='append', type=parse_route, default=[], help='Decode an exact Walking route, for example 1422:14047')
    args = parser.parse_args()
    addon = args.addon.resolve()
    try:
        manifest = verify_manifest(addon)
        entries, packs = load_order(addon, manifest)
        zones = dict(verify_route_pack(addon / name) for name in packs)
        result = {'build': manifest['Build'], 'verifiedPayloadFiles': len(manifest['Files']),
                  'registeredZonePacks': len(zones), 'walkingSelections': sum(zones.values())}
        if args.lua or args.route:
            result['routes'] = lua_checks(addon, entries, packs, args.route)
            result['lua51Checked'] = True
        print(json.dumps(result, indent=2))
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, f'{exc}\n')


if __name__ == '__main__':
    main()
