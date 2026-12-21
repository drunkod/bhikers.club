"""Read-only, stdlib-only validation of the shared Android/reference comparison fixtures."""
from collections import Counter
import json
import math
from pathlib import Path

DATA = Path(__file__).resolve().parents[1] / 'data'
LAYERS = ('online', 'meetups', 'newcomers', 'parking', 'workshops', 'shops', 'districts',
          'cycleways', 'beginner', 'amateur', 'userRoutes')
SCENES = ('base', 'menu', 'cluster', 'unclustered', 'card', 'routes',
          'new-route', 'personal', 'empty', 'offline', 'error')


def need(check, message):
    if not check:
        raise ValueError(message)


def load():
    with_files = ('catalog.json', 'chelyabinsk.geojson', 'personal.geojson', 'scenes.json')
    return tuple(json.loads((DATA / name).read_text(encoding='utf-8')) for name in with_files)


def coordinate(p):
    need(isinstance(p, list) and len(p) == 2 and
         all(type(x) in (float, int) and math.isfinite(x) for x in p), 'invalid coordinate')
    # Deliberately local bounds: catches [lat,lon] reversal that legal WGS84 bounds do not.
    need(61.30 < p[0] < 61.50 and 55.06 < p[1] < 55.26, 'wrong axis order or outside test city')


def check_geometry(geom):
    kind, coords = geom['type'], geom['coordinates']
    if kind == 'Polygon':
        need(len(coords) > 0, 'empty polygon')
        for ring in coords:
            need(len(ring) >= 4 and ring[0] == ring[-1], 'unclosed polygon')
            for pt in ring:
                coordinate(pt)
    elif kind == 'LineString':
        need(len(coords) >= 2 and coords[0] != coords[1], 'empty or invalid line')
        for pt in coords:
            coordinate(pt)
    else:
        need(kind == 'Point', 'unsupported geometry')
        coordinate(coords)


def visible_features(common, private, scene):
    """Filter only. Coordinates and common model are never mutated by a scene."""
    if scene['dataState'] in ('empty', 'error'):
        return []
    visible = set(scene['visibleLayerIds'])
    result = [f for f in common['features'] if f['properties']['layerId'] in visible]
    return result + (list(private['features']) if scene['showPersonal'] else [])


def validate(catalog, common, private, selection):
    need(catalog['schemaVersion'] == selection['schemaVersion'] == 1, 'unsupported fixture version')
    need([b['id'] for b in catalog['basemaps']] == ['osm','cycle','topo'], 'incompatible basemap IDs')
    layer_rows = catalog['layers']
    ids = [row['id'] for row in layer_rows]
    need(tuple(ids) == LAYERS and len({r['referenceId'] for r in layer_rows}) == len(ids),
         'layer IDs, order, or source mapping changed')
    need(all(r['cluster'] == (r['geometry'] == 'Point') for r in layer_rows), 'bad clustering policy')
    geo_by_id = {r['id']: r['geometry'] for r in layer_rows}
    feature_ids = set()
    for collection, scope in ((common, 'shared'), (private, 'local')):
        need(collection['type'] == 'FeatureCollection', 'not a FeatureCollection')
        for f in collection['features']:
            props, geo = f['properties'], f['geometry']
            need(f['type'] == 'Feature' and isinstance(f['id'], str)
                 and f['id'] and f['id'] not in feature_ids, 'duplicate or invalid feature ID')
            feature_ids.add(f['id'])
            need(props['appearanceScope'] == scope and props['synthetic'] is True, 'invalid scope or data origin')
            need(all(isinstance(props.get(k), str) and props[k].strip() for k in ('title','summary')),
                 'missing card text')
            allowed = {'appearanceScope', 'synthetic', 'title', 'summary', 'layerId', 'purpose', 'frequency'}
            need(set(props) <= allowed, 'unexpected property; do not include personal or backend fields')
            lid = props['layerId']
            if scope == 'shared':
                need(geo_by_id.get(lid) == geo['type'], 'unknown layer or wrong geometry')
            else:
                need(lid == 'drawings', 'private drawing leaked into a community category')
            if lid == 'userRoutes':
                need(props['purpose'] in catalog['routePurpose'] and
                     props['frequency'] in catalog['routeFrequency'], 'unknown route details')
            check_geometry(geo)
    need({f['properties']['layerId'] for f in common['features']} == set(ids), 'untested layer')
    coordinate(selection['center'])
    need(selection['viewport'] == {'widthDp':390, 'heightDp':844, 'devicePixelRatio':1}, 'unexpected viewport')
    need({s['id'] for s in selection['scenes']} == set(SCENES)
         and len(selection['scenes']) == len(SCENES), 'scene IDs missing or duplicated')
    for s in selection['scenes']:
        need(set(s['visibleLayerIds']) <= set(ids), 'scene references unknown layer')
        need(s['dataState'] in ('ready','empty','error','offlineCached'), 'unknown data state')
        need(1 <= s['leafletZoom'] <= 17, 'scene outside zoom limits')
        visible_ids = {f['id'] for f in visible_features(common,private,s)}
        projection = visible_features(common, private, s)
        expected = s['expected']
        need([f['id'] for f in projection] == expected['sourceFeatureIds'], 'unexpected source IDs')
        need(dict(Counter(f['properties']['layerId'] for f in projection)) == expected['countByLayer'],
             'unexpected layer counts')
        need(dict(Counter(f['geometry']['type'] for f in projection)) == expected['countByGeometry'],
             'unexpected geometry counts')
        need([f['id'] for f in projection if f['geometry']['type'] == 'LineString'] == expected['trackIds'],
             'unexpected track IDs')
        need(not s['selectedFeatureId'] or s['selectedFeatureId'] in visible_ids, 'selected invisible feature')
        if 'expectedClusterMemberIds' in s:
            need(set(s['expectedClusterMemberIds']) == visible_ids
                 and s['leafletZoom'] < catalog['leafletZoom']['disableClusteringAt'], 'inconsistent cluster')
        if 'draftLine' in s:
            check_geometry({'type':'LineString','coordinates':s['draftLine']})
            need(s['purpose'] in catalog['routePurpose'] and s['frequency'] in catalog['routeFrequency'],
                 'invalid route form')


if __name__ == '__main__':
    data = load()
    validate(*data)
    print(f'PASS: {len(data[0]["layers"])} layers, {len(data[1]["features"])} shared features, '
          f'{len(data[2]["features"])} private, {len(data[3]["scenes"])} scenes.')
