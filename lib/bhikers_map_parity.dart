/// Deterministic, read-only demo data shared by both Bhikers map engines.
/// Inject `rootBundle.loadString` on Flutter or `File(path).readAsString()` on a host.
library;

import 'dart:convert';

typedef ParityJson = Map<String, dynamic>;
typedef ParityTextReader = Future<String> Function(String key);

const mapParityAssetPrefix = 'assets/map_parity/data';

Map<String, dynamic> _object(Object? v, String field) {
  if (v is! Map<String, dynamic>) throw FormatException('Expected object: $field');
  return v;
}

List<dynamic> _array(Object? v, String field) {
  if (v is! List) throw FormatException('Expected list: $field');
  return v;
}

String _string(Object? v, String field) {
  if (v is! String || v.isEmpty) throw FormatException('Expected text: $field');
  return v;
}

/// Input to an engine GeoJSON source. Geometry storage is string-encoded and
/// decoded afresh on access so one consumer cannot mutate another view.
class ParityFeature {
  final String id, layerId, title, summary, appearanceScope, geometryType;
  final String _serialized;

  ParityFeature._(this.id, this.layerId, this.title, this.summary,
      this.appearanceScope, this.geometryType, this._serialized);

  static ParityFeature _read(dynamic raw, String scope) {
    final f = _object(raw, 'feature');
    final p = _object(f['properties'], 'properties');
    final g = _object(f['geometry'], 'geometry');
    if (f['type'] != 'Feature' || p['synthetic'] != true ||
        p['appearanceScope'] != scope) {
      throw const FormatException('Not a scoped synthetic Feature');
    }
    _array(g['coordinates'], 'coordinates');
    return ParityFeature._(_string(f['id'], 'id'),
        _string(p['layerId'], 'layerId'), _string(p['title'], 'title'),
        _string(p['summary'], 'summary'), scope, _string(g['type'], 'geometry.type'),
        jsonEncode(f));
  }

  ParityJson toGeoJson() => jsonDecode(_serialized) as ParityJson;
}

class ParityLayer {
  final String id, title, group, referenceId, geometryType;
  final bool clustered;

  ParityLayer._(this.id, this.title, this.group, this.referenceId,
      this.geometryType, this.clustered);

  static ParityLayer _read(dynamic raw) {
    final p = _object(raw, 'layer');
    if (p['cluster'] is! bool) throw const FormatException('Invalid cluster flag');
    return ParityLayer._(_string(p['id'], 'layer.id'), _string(p['title'], 'title'),
        _string(p['group'], 'group'), _string(p['referenceId'], 'referenceId'),
        _string(p['geometry'], 'geometry'), p['cluster'] as bool);
  }
}

class ParityScene {
  final String id, dataState;
  final int leafletZoom;
  final List<String> visibleLayerIds;
  final String? selectedFeatureId;
  final bool showPersonal;
  final String _serialized;

  ParityScene._(this.id, this.dataState, this.leafletZoom, this.visibleLayerIds,
      this.selectedFeatureId, this.showPersonal, this._serialized);

  static ParityScene _read(dynamic raw) {
    final p = _object(raw, 'scene');
    return ParityScene._(_string(p['id'], 'scene.id'), _string(p['dataState'], 'state'),
        p['leafletZoom'] as int,
        List<String>.unmodifiable(_array(p['visibleLayerIds'], 'visibleLayerIds').cast<String>()),
        p['selectedFeatureId'] as String?, p['showPersonal'] as bool, jsonEncode(p));
  }

  ParityJson toJson() => jsonDecode(_serialized) as ParityJson;
}

/// Read once per opened fixture set. Selecting a scene/layer never writes
/// to the map provider, shared features, another profile, or the asset bundle.
class MapParityDataset {
  final List<ParityLayer> layers;
  final Map<String, ParityScene> scenes;
  final List<double> centerLonLat;
  final List<ParityFeature> _shared, _private;
  final String _catalog;

  MapParityDataset._(this.layers, this.scenes, this.centerLonLat, this._shared,
      this._private, this._catalog);

  static Future<MapParityDataset> load(ParityTextReader reader,
      {String prefix = mapParityAssetPrefix}) async {
    Future<ParityJson> read(String file) async =>
        _object(jsonDecode(await reader('$prefix/$file')), file);
    final docs = await Future.wait([
      read('catalog.json'), read('chelyabinsk.geojson'), read('personal.geojson'),
      read('scenes.json'),
    ]);
    final catalog = docs[0], matrix = docs[3];
    if (catalog['schemaVersion'] != 1 || matrix['schemaVersion'] != 1) {
      throw const FormatException('Unsupported map fixture schema');
    }
    List<ParityFeature> features(ParityJson c, String scope) {
      if (c['type'] != 'FeatureCollection') throw const FormatException('Expected collection');
      return List.unmodifiable(_array(c['features'], 'features').map((x) => ParityFeature._read(x, scope)));
    }
    final shared = features(docs[1], 'shared'), personal = features(docs[2], 'local');
    final layers = _array(catalog['layers'], 'layers').map(ParityLayer._read).toList();
    final known = {for (final l in layers) l.id: l.geometryType};
    final ids = <String>{};
    for (final f in [...shared, ...personal]) {
      if (!ids.add(f.id) || (f.appearanceScope == 'local'
          ? f.layerId != 'drawings' : known[f.layerId] != f.geometryType)) {
        throw FormatException('Invalid feature ID, layer or geometry: ${f.id}');
      }
    }
    final scenes = <String, ParityScene>{};
    for (final scene in _array(matrix['scenes'], 'scenes').map(ParityScene._read)) {
      if (scenes.containsKey(scene.id) || !scene.visibleLayerIds.every(known.containsKey)) {
        throw FormatException('Invalid scene: ${scene.id}');
      }
      scenes[scene.id] = scene;
    }
    final center = _array(matrix['center'], 'center').cast<num>().map((n) => n.toDouble());
    if (center.length != 2) throw const FormatException('Invalid center');
    return MapParityDataset._(List.unmodifiable(layers), Map.unmodifiable(scenes),
        List.unmodifiable(center), shared, personal, jsonEncode(catalog));
  }

  ParityJson catalogJson() => jsonDecode(_catalog) as ParityJson;

  List<ParityFeature> select(Iterable<String> visibleLayerIds,
      {bool includePersonal = false}) {
    final ids = visibleLayerIds.toSet();
    return List.unmodifiable([
      ..._shared.where((f) => ids.contains(f.layerId)),
      if (includePersonal) ..._private,
    ]);
  }

  List<ParityFeature> inScene(String id) {
    final s = scenes[id];
    if (s == null) throw ArgumentError.value(id, 'id', 'unknown scene');
    if (s.dataState == 'empty' || s.dataState == 'error') return const [];
    return select(s.visibleLayerIds, includePersonal: s.showPersonal);
  }

  /// Real geographic features only. Do not mix in UI screen coordinates.
  static ParityJson collection(Iterable<ParityFeature> features) => {
        'type': 'FeatureCollection',
        'features': features.map((f) => f.toGeoJson()).toList(),
      };
}
