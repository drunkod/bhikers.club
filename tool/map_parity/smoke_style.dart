import 'dart:convert';
import 'dart:io';
import '../../lib/bhikers_map_parity.dart';
import '../../lib/maplibre_driver/style.dart';

void check(bool v, String m) {
  if (!v) throw StateError(m);
}

Future<void> main(List<String> args) async {
  final d = await MapParityDataset.load((s) => File(s).readAsString());
  for (final scene in d.scenes.values) {
    final offline = scene.dataState == 'offlineCached';
    final s =
        jsonDecode(
              buildCommunityStyle(
                data: d,
                visible: scene.visibleLayerIds.toSet(),
                drawings: d
                    .select({}, includePersonal: true)
                    .map((f) => f.toGeoJson())
                    .toList(),
                showDrawings: scene.showPersonal,
                showNames: true,
                cycleAccent: true,
                spriteUrl: "file:///test/pins",
                accentColor: "#2866bc",
                offlineUrl: offline ? 'pmtiles://file:///test.pmtiles' : null,
              ),
            )
            as J;
    final layers = s['layers'] as List, sources = s['sources'] as J;
    check(s['version'] == 8, 'version');
    final testTemplates = layers
        .where((l) => l['layout']?['icon-image'] != null)
        .map((l) => l['layout']['icon-image'])
        .toSet();
    check(
      testTemplates.length == 6 && s['sprite'] == 'file:///test/pins',
      'six anchored pin sprites',
    );
    final accent = layers.singleWhere((l) => l['id'] == 'cycle-accent');
    check(
      jsonEncode(accent['filter']).contains('subclass') &&
          accent['paint']['line-color'] == '#2866bc',
      'OpenMapTiles cycleway class and custom colour',
    );
    check(
      (sources['base']['url'] as String).startsWith(
        offline ? 'pmtiles://file:///' : 'https://tiles.openfreemap.org/',
      ),
      'source',
    );
    check(s.containsKey('glyphs') != offline, 'glyphs');
    check(
      layers.map((x) => x['id']).toSet().length == layers.length,
      'duplicate layer',
    );
    for (final l in layers) {
      check(
        l['source'] == null || sources.containsKey(l['source']),
        'missing source',
      );
    }
    final fs = [
      for (final entry in sources.entries.where((e) => e.key != 'base'))
        ...entry.value['data']['features'] as List,
    ];
    final ids = fs.map((f) => f['id']).toSet();
    final expected = d.inScene(scene.id).map((f) => f.id).toSet();
    check(
      ids.length == expected.length && ids.containsAll(expected),
      'scene ' + scene.id,
    );
    if (offline) {
      check(!jsonEncode(s).contains('https://'), 'offline must not fetch');
    }
    if (args.isNotEmpty) {
      File('${args.first}/${scene.id}.json').writeAsStringSync(jsonEncode(s));
    }
  }
  J buildReal(String? localGlyphs, {bool showNames = true}) =>
      jsonDecode(
            buildCommunityStyle(
              data: d,
              visible: {'meetups', 'userRoutes'},
              drawings: [],
              showDrawings: false,
              showNames: showNames,
              cycleAccent: false,
              spriteUrl: 'file:///test/pins',
              offlineUrl: 'pmtiles://file:///chelyabinsk-central.pmtiles',
              realOffline: true,
              offlineGlyphs: localGlyphs,
            ),
          )
          as J;
  final real = buildReal(null);
  final source = real['sources']['base'] as J;
  check(
    source['url'] == 'pmtiles://file:///chelyabinsk-central.pmtiles',
    'real native local source',
  );
  check(
    source['attribution'] == communityOsmAttribution,
    'real OSM attribution',
  );
  check(
    !real.containsKey('glyphs') && real['sprite'] == 'file:///test/pins',
    'no remote rendering assets in real scene',
  );
  check(
    (real['layers'] as List).any((l) => l['source-layer'] == 'waterway'),
    'waterway source layer',
  );
  const localGlyphs = 'file:///test/noto/{fontstack}/{range}.pbf';
  final labeled = buildReal(localGlyphs);
  final unlabelled = buildReal(localGlyphs, showNames: false);
  bool hasStreetNames(J style) =>
      (style['layers'] as List).any((l) => l['id'] == 'names');
  check(
    labeled['glyphs'] == localGlyphs && hasStreetNames(labeled),
    'real-offline street labels use the local glyph pack',
  );
  check(!hasStreetNames(unlabelled), 'personal street-name toggle');
  check(
    !buildReal(
      'https://invalid.example/{fontstack}/{range}.pbf',
    ).containsKey('glyphs'),
    'offline must never reach an online glyph endpoint',
  );
  if (args.isNotEmpty) {
    File('${args.first}/offline-real.json').writeAsStringSync(jsonEncode(real));
    File(
      '${args.first}/offline-real-labels.json',
    ).writeAsStringSync(jsonEncode(labeled));
    File(
      '${args.first}/offline-real-hide-labels.json',
    ).writeAsStringSync(jsonEncode(unlabelled));
  }
  print(
    'PASS: ${d.scenes.length} fixture styles + 3 real-offline styles; feature IDs, clusters, private isolation, local rendering resources, attribution.',
  );
}
