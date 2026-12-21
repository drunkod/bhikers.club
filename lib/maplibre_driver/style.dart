import 'dart:convert';
import '../bhikers_map_parity.dart';

// A v8 native map style; all POIs, polygons, clusters and drawn lines are
// geographic sources. The overlay never relies on Flutter screen coordinates.
typedef J = Map<String, dynamic>;
const communityOsmAttribution =
    '<a href="https://openfreemap.org/">OpenFreeMap</a> · '
    '<a href="https://openmaptiles.org/">OpenMapTiles</a> · '
    '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>';
const openTiles = 'https://tiles.openfreemap.org/planet';
const communityMapFontStack = 'Noto Sans Regular';
const openGlyphs =
    'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf';
J _collection(Iterable<J> f) => {
  'type': 'FeatureCollection',
  'features': f.toList(),
};
String buildCommunityStyle({
  required MapParityDataset data,
  required Set<String> visible,
  required List<J> drawings,
  required bool showDrawings,
  required bool showNames,
  required bool cycleAccent,
  String accentColor = '#21835e',
  String? spriteUrl,
  required String? offlineUrl,
  bool realOffline = false,
  String? offlineGlyphs,
  List<List<double>> draft = const [],
}) {
  final offline = offlineUrl != null;
  if (offlineUrl != null && !offlineUrl.startsWith('pmtiles://file:///')) {
    throw ArgumentError('Expected an absolute local PMTiles source');
  }
  // A missing/incomplete glyph set disables text offline. Never use the
  // public glyphs endpoint as fallback for offline cartography.
  final glyphs = !offline
      ? openGlyphs
      : realOffline && (offlineGlyphs?.startsWith('file:///') ?? false)
      ? offlineGlyphs
      : null;
  final sources = <String, dynamic>{
    'base': {
      'type': 'vector',
      'url': offlineUrl ?? openTiles,
      'attribution': offline && !realOffline
          ? 'Bhikers synthetic PMTiles test area'
          : communityOsmAttribution,
    },
  };
  final layers = <J>[
    {
      'id': 'land',
      'type': 'background',
      'paint': {'background-color': '#f3efe3'},
    },
  ];
  void base(
    String id,
    String sourceLayer,
    String type,
    J paint, {
    dynamic filter,
    J? layout,
  }) {
    layers.add({
      'id': id,
      'source': 'base',
      'source-layer': sourceLayer,
      'type': type,
      'paint': paint,
      if (filter != null) 'filter': filter,
      if (layout != null) 'layout': layout,
    });
  }

  base(
    'parks',
    'landuse',
    'fill',
    {'fill-color': '#c3ddae'},
    filter: [
      'in',
      ['get', 'class'],
      [
        'literal',
        ['grass', 'wood', 'forest', 'recreation_ground'],
      ],
    ],
  );
  base('green', 'park', 'fill', {'fill-color': '#c3ddae'});
  base('water', 'water', 'fill', {'fill-color': '#9dcced'});
  base('streams', 'waterway', 'line', {
    'line-color': '#9dcced',
    'line-width': 1.2,
  });
  base('buildings', 'building', 'fill', {
    'fill-color': '#d4c6b7',
    'fill-outline-color': '#cbbcac',
  });
  base('roads', 'transportation', 'line', {
    'line-color': '#fefcf3',
    'line-width': [
      'interpolate',
      ['linear'],
      ['zoom'],
      6,
      0.6,
      13,
      2.4,
      18,
      8,
    ],
  });
  if (cycleAccent)
    base(
      'cycle-accent',
      'transportation',
      'line',
      {'line-color': accentColor, 'line-width': 3},
      filter: [
        'any',
        [
          '==',
          ['get', 'subclass'],
          'cycleway',
        ],
        [
          '==',
          ['get', 'class'],
          'cycleway',
        ],
      ],
    );
  if (showNames && glyphs != null)
    base(
      'names',
      'transportation_name',
      'symbol',
      {
        'text-color': '#58514d',
        'text-halo-color': '#fffdf4',
        'text-halo-width': 1,
      },
      layout: {
        'symbol-placement': 'line',
        'text-field': [
          'coalesce',
          ['get', 'name:ru'],
          ['get', 'name'],
          '',
        ],
        'text-font': [communityMapFontStack],
        'text-size': 12,
      },
    );
  if (showNames && glyphs != null)
    base(
      'place-names',
      'place',
      'symbol',
      {
        'text-color': '#534f4a',
        'text-halo-color': '#fffdf4',
        'text-halo-width': 1.2,
      },
      layout: {
        'text-field': [
          'coalesce',
          ['get', 'name:ru'],
          ['get', 'name'],
          '',
        ],
        'text-font': [communityMapFontStack],
        'text-size': 13,
      },
    );
  final features = data.select(visible);
  const colours = {
    'online': '#56a963',
    'meetups': '#4878bc',
    'newcomers': '#b16d38',
    'parking': '#536ac6',
    'workshops': '#837099',
    'shops': '#aa405b',
    'cycleways': '#258560',
    'beginner': '#44a578',
    'amateur': '#bd6139',
    'userRoutes': '#624795',
    'districts': '#4379a6',
  };
  for (final layer in data.layers) {
    final id = 'c-${layer.id}', color = colours[layer.id] ?? '#534dca';
    sources[id] = {
      'type': 'geojson',
      'data': _collection(
        features.where((f) => f.layerId == layer.id).map((f) {
          final json = f.toGeoJson();
          if (f.layerId == 'meetups') {
            (json['properties'] as J)['localPostId'] = f.id;
          }
          return json;
        }),
      ),
      if (layer.clustered) ...{
        'cluster': true,
        'clusterRadius': 40,
        'clusterMaxZoom': 14,
      },
    };
    switch (layer.geometryType) {
      case 'Point':
        layers.add({
          'id': id,
          'source': id,
          'type': 'circle',
          'paint': {
            'circle-radius': [
              'case',
              ['has', 'point_count'],
              12,
              6,
            ],
            'circle-color': color,
            if (spriteUrl != null)
              'circle-opacity': [
                'case',
                ['has', 'point_count'],
                1,
                0,
              ],
            if (spriteUrl != null)
              'circle-stroke-opacity': [
                'case',
                ['has', 'point_count'],
                1,
                0,
              ],
            'circle-stroke-width': 2,
            'circle-stroke-color': '#fff',
          },
        });
        if (spriteUrl != null)
          layers.add({
            'id': '$id-pin',
            'source': id,
            'type': 'symbol',
            'filter': [
              '!',
              ['has', 'point_count'],
            ],
            'layout': {
              'icon-image': layer.id,
              'icon-allow-overlap': true,
              'icon-anchor': 'bottom',
              'icon-ignore-placement': true,
            },
          });
        if (glyphs != null)
          layers.add({
            'id': '$id-count',
            'source': id,
            'type': 'symbol',
            'filter': ['has', 'point_count'],
            'layout': {
              'text-font': [communityMapFontStack],
              'text-field': [
                'to-string',
                ['get', 'point_count'],
              ],
              'text-size': 12,
              'text-allow-overlap': true,
            },
            'paint': {'text-color': '#ffffff'},
          });
        break;
      case 'LineString':
        layers.add({
          'id': id,
          'source': id,
          'type': 'line',
          'paint': {
            'line-width': 4,
            'line-color': layer.id == 'cycleways' && cycleAccent
                ? accentColor
                : color,
          },
        });
        break;
      case 'Polygon':
        layers.add({
          'id': id,
          'source': id,
          'type': 'fill',
          'paint': {
            'fill-color': color,
            'fill-opacity': 0.16,
            'fill-outline-color': color,
          },
        });
        break;
    }
  }
  final private = [
    if (showDrawings) ...drawings,
    if (draft.isNotEmpty)
      {
        'type': 'Feature',
        'properties': {'title': 'Черновик'},
        'geometry': {'type': 'Point', 'coordinates': draft.last},
      },
    if (draft.length > 1)
      {
        'type': 'Feature',
        'properties': {'title': 'Черновик'},
        'geometry': {'type': 'LineString', 'coordinates': draft},
      },
  ];
  sources['personal'] = {'type': 'geojson', 'data': _collection(private)};
  layers.add({
    'id': 'personal',
    'source': 'personal',
    'type': 'line',
    'filter': [
      '==',
      ['geometry-type'],
      'LineString',
    ],
    'paint': {
      'line-color': '#a8439d',
      'line-width': 4,
      'line-dasharray': [2, 1],
    },
  });
  layers.add({
    'id': 'draft-point',
    'source': 'personal',
    'type': 'circle',
    'filter': [
      '==',
      ['geometry-type'],
      'Point',
    ],
    'paint': {'circle-radius': 4, 'circle-color': '#a8439d'},
  });
  return jsonEncode({
    'version': 8,
    if (glyphs != null) 'glyphs': glyphs,
    if (spriteUrl != null) 'sprite': spriteUrl,
    'sources': sources,
    'layers': layers,
  });
}
