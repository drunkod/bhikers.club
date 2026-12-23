import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart';
import 'package:maplibre/maplibre.dart' as ml;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../bhikers_map_parity.dart';
import '../community_map/community_map_shell.dart';
import '../community_map/community_map_dialogs.dart';
import '../community_map/community_fixture_timeline.dart';
import '../community_map/community_reference_frame.dart';
import 'style.dart';
import 'startup_policy.dart';

const _parityScene = String.fromEnvironment('BHIKERS_MAP_SCENE');
const _realArchive = 'assets/map_parity/basemap/chelyabinsk-central.pmtiles';
const _syntheticArchive = 'assets/map_parity/basemap/city-sample.pmtiles';
const _glyphAssets = 'assets/map_parity/glyphs/$communityMapFontStack';
const _offlineGlyphRanges = ['0-255.pbf', '1024-1279.pbf', '8448-8703.pbf'];

// A real route of Bhikers, not a standalone map demo. Use named profile IDs
// here when the app adds sign-in; current Bhikers is single-profile per device.
class MapLibreCommunityMap extends StatefulWidget {
  const MapLibreCommunityMap({super.key, this.profileId = 'local'});
  final String profileId;
  @override
  State<MapLibreCommunityMap> createState() => _CommunityMapState();
}

class _CommunityMapState extends State<MapLibreCommunityMap> {
  MapParityDataset? d;
  SharedPreferences? prefs;
  ml.MapController? controller;
  Set<String> visible = {'districts'};
  List<J> drawings = [];
  List<List<double>> draft = [];
  bool names = true,
      accented = false,
      offline = false,
      drawing = false,
      own = true;
  bool ready = false, realOffline = false;
  bool focusRegionalAfterStyle = false;
  bool loading = false, sceneEmpty = false, fixtureFailureRetried = false;
  String? offlineUrl, spriteUrl, glyphUrl, error;
  String accentColor = '#21835e';
  String? doc, selectedTimelineId;
  double zoom = 9;
  String get key => 'bhikers.maplibre.v1.${widget.profileId}';
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool retry = false}) async {
    if (loading) return;
    if (retry && _parityScene == 'error') fixtureFailureRetried = true;
    setState(() => loading = true);
    try {
      final loaded = await MapParityDataset.load(rootBundle.loadString);
      final pref = await SharedPreferences.getInstance();
      final cfg = jsonDecode(pref.getString(key) ?? '{}') as J;
      final sceneId = switch (_parityScene) {
        '' => 'base',
        'offline-real' => 'offline',
        _ => _parityScene,
      };
      final scene = loaded.scenes[sceneId];
      if (scene == null) throw const FormatException('Unknown parity scene');
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final haveRealArchive = manifest.listAssets().contains(_realArchive);
      if (_parityScene == 'offline-real' && !haveRealArchive) {
        throw const FormatException('Нет файла офлайн-карты центра Челябинска');
      }
      final useRealArchive = haveRealArchive && _parityScene != 'offline';
      final dir = (await getApplicationSupportDirectory()).path;
      final file = File(
        useRealArchive
            ? '$dir/chelyabinsk-central.pmtiles'
            : '$dir/bhikers-synthetic-map-v1.pmtiles',
      );
      final blob = await rootBundle.load(
        useRealArchive ? _realArchive : _syntheticArchive,
      );
      final archiveBytes = blob.buffer.asUint8List(
        blob.offsetInBytes, blob.lengthInBytes,
      );
      if (useRealArchive && !isBundledRegionalMap(archiveBytes)) {
        throw const FormatException('Локальная карта Челябинска повреждена');
      }
      await file.writeAsBytes(archiveBytes, flush: true);
      if (!mounted) return;
      realOffline = useRealArchive;
      offlineUrl = 'pmtiles://${file.uri}';
      final spritePath = '${file.parent.path}/community-pin-v1';
      for (final suffix in ['.png', '.json', '@2x.png', '@2x.json']) {
        final bytes = await rootBundle.load(
          'assets/map_parity/sprites/pins$suffix',
        );
        await File('$spritePath$suffix').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          flush: true,
        );
      }
      final localGlyphs = useRealArchive
          ? await _localGlyphTemplate(manifest, dir)
          : null;
      if (!mounted) return;
      glyphUrl = localGlyphs;
      spriteUrl = Uri.file(spritePath).toString();
      if (const ['#21835e', '#2866bc', '#943ab4'].contains(cfg['accentColor']))
        accentColor = cfg['accentColor'] as String;
      d = loaded;
      prefs = pref;
      final saved = (cfg['layers'] as List?)?.whereType<String>();
      visible =
          (_parityScene.isEmpty && saved != null
                  ? saved
                  : scene.visibleLayerIds)
              .toSet();
      names = cfg['names'] != false;
      accented = cfg['cycle'] == true;
      final initial = initialMapView(
        labCandidate: !kReleaseMode,
        hasRealArchive: realOffline,
        parityScene: _parityScene,
        sceneState: scene.dataState,
        savedOffline: cfg['offline'] is bool ? cfg['offline'] as bool : null,
        fixtureZoom: scene.leafletZoom.toDouble() - 1,
      );
      offline = initial.offline;
      own = cfg['own'] != false;
      zoom = initial.zoom;
      drawings = (cfg['drawings'] as List? ?? []).whereType<J>().toList();
      if (_parityScene == 'personal')
        drawings = loaded
            .select({}, includePersonal: true)
            .map((f) => f.toGeoJson())
            .toList();
      sceneEmpty = scene.dataState == 'empty';
      error = scene.dataState == 'error' && !fixtureFailureRetried
          ? 'Данные сообщества не загрузились'
          : null;
      if (sceneEmpty || error != null) selectedTimelineId = null;
      _render();
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось открыть карту: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<String?> _localGlyphTemplate(
    AssetManifest manifest,
    String dir,
  ) async {
    final files = manifest.listAssets().toSet();
    if (!_offlineGlyphRanges.every((f) => files.contains('$_glyphAssets/$f'))) {
      return null;
    }
    try {
      final glyphRoot = Directory('$dir/noto-sans-v1');
      final stack = await Directory(
        '${glyphRoot.path}/$communityMapFontStack',
      ).create(recursive: true);
      for (final name in _offlineGlyphRanges) {
        final bytes = await rootBundle.load('$_glyphAssets/$name');
        if (bytes.lengthInBytes == 0) return null;
        await File('${stack.path}/$name').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          flush: true,
        );
      }
      return '${glyphRoot.uri}{fontstack}/{range}.pbf';
    } on FileSystemException {
      return null;
    } on FlutterError {
      return null;
    }
  }

  Future<void> _save() async {
    if (_parityScene.isNotEmpty) return;
    await prefs?.setString(
      key,
      jsonEncode({
        'layers': visible.toList(),
        'names': names,
        'accentColor': accentColor,
        'cycle': accented,
        'offline': offline,
        'own': own,
        'drawings': drawings,
      }),
    );
  }

  void _render({bool save = false}) {
    if (d == null) return;
    final next = buildCommunityStyle(
      data: d!,
      visible: visible,
      drawings: drawings,
      showDrawings: own,
      showNames: names,
      cycleAccent: accented,
      accentColor: accentColor,
      spriteUrl: spriteUrl,
      offlineUrl: offline ? offlineUrl : null,
      realOffline: realOffline,
      offlineGlyphs: glyphUrl,
      draft: draft,
    );
    if (next != doc) {
      final previous = doc;
      doc = next;
      final map = controller;
      if (map != null && ready && previous != null) {
        final before = jsonDecode(previous) as J, after = jsonDecode(next) as J;
        final a = after['sources'] as J, b = before['sources'] as J;
        if (jsonEncode(a['base']) == jsonEncode(b['base']) &&
            jsonEncode(before['layers']) == jsonEncode(after['layers']) &&
            map.style != null) {
          for (final entry in a.entries.where((e) => e.key != 'base')) {
            final payload = jsonEncode(entry.value['data']);
            if (payload != jsonEncode(b[entry.key]['data'])) {
              map.style!
                  .updateGeoJsonSource(id: entry.key, data: payload)
                  .catchError((Object _) {
                    if (mounted && doc == next) {
                      ready = false;
                      map.setStyle(next);
                    }
                  });
            }
          }
        } else {
          ready = false;
          map.setStyle(next);
        }
      } else if (map != null) {
        ready = false;
        map.setStyle(next);
      }
    }
    if (mounted) setState(() {});
    if (save) _save();
  }

  void _zoom(double delta, {ml.Geographic? center}) {
    final c = controller;
    if (c == null || !ready) return;
    c.animateCamera(
      zoom: (c.getCamera().zoom + delta).clamp(0, 20).toDouble(),
      center: center,
      nativeDuration: const Duration(milliseconds: 180),
    );
  }

  Future<void> _tap(ml.MapEvent event) async {
    if (event is! ml.MapEventClick || d == null || controller == null) return;
    if (drawing) {
      draft = [
        ...draft,
        [event.point.lon, event.point.lat],
      ];
      _render();
      return;
    }
    if (!ready) return;
    final known = [
      ...visible.map((id) => 'c-$id'),
      ...d!.layers
          .where((l) => l.clustered && visible.contains(l.id))
          .map((l) => 'c-${l.id}-pin'),
      'personal',
    ];
    final hits = controller!.featuresInRect(
      Rect.fromCenter(center: event.screenPoint, width: 16, height: 16),
      layerIds: known,
    );
    if (hits.isEmpty) return;
    final front = hits.first.properties;
    if (front['cluster'] == true || front.containsKey('point_count')) {
      _zoom(2, center: event.point);
      return;
    }
    final title = front['title'];
    if (title == null || !mounted) return;
    await activateCommunityMapFeature(
      context,
      title: title.toString(),
      localPostId: front['localPostId']?.toString(),
      showDetails: front['layerId'] != 'meetups',
      summary: front['summary']?.toString() ?? '',
    );
  }

  Future<void> _timelineSelected(CommunityTimelineEntry entry) async {
    final dataset = d;
    if (dataset == null || drawing || loading || sceneEmpty || error != null)
      return;
    final matches = dataset.select({'meetups'}).where((f) => f.id == entry.id);
    if (matches.isEmpty) return;
    final feature = matches.first;
    final geometry = feature.toGeoJson()['geometry'] as J;
    final coordinates = (geometry['coordinates'] as List).cast<num>();
    selectedTimelineId = entry.id;
    visible = {...visible, 'meetups'};
    _render();
    final map = controller;
    if (map != null && ready) {
      await map.animateCamera(
        center: ml.Geographic(
          lon: coordinates[0].toDouble(),
          lat: coordinates[1].toDouble(),
        ),
        zoom: map.getCamera().zoom.clamp(15.0, 20.0).toDouble(),
        nativeDuration: const Duration(milliseconds: 180),
      );
    }
    if (!mounted || selectedTimelineId != entry.id) return;
    await activateCommunityMapFeature(
      context,
      title: feature.title,
      summary: feature.summary,
      localPostId: feature.id,
      showDetails: false,
    );
  }

  Future<void> _finish() async {
    if (draft.length < 2) return;
    final result = await showCommunityRouteDialog(context);
    if (!mounted) return;
    if (result != null) {
      drawings = [
        ...drawings,
        {
          'type': 'Feature',
          'properties': {
            'title': 'Мой маршрут',
            'summary': result.summary,
            'purpose': result.purpose,
            'frequency': result.frequency,
            'appearanceScope': 'local',
          },
          'geometry': {'type': 'LineString', 'coordinates': draft},
        },
      ];
      own = true;
    }
    drawing = false;
    draft = [];
    _render(save: result != null);
  }

  // This is a deliberate user choice, never a silent rewrite of online mode.
  void _selectOffline(bool value) {
    if (offline == value) return;
    offline = value;
    focusRegionalAfterStyle = value && realOffline && _parityScene.isEmpty;
    _render(save: true);
  }

  /// Pinned MapLibre 0.3.1 has no public tile/source error event. Offer the
  /// local map while online without falsely treating style-loaded as tiles OK.
  bool get _offerLocal =>
      !kReleaseMode && _parityScene.isEmpty && realOffline && !offline &&
      !drawing && !sceneEmpty && error == null;

  Future<void> _settings() => showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(
        builder: (ctx, refresh) {
          void toggle(void Function() fn) {
            fn();
            _render(save: true);
            refresh(() {});
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('Мой вид карты')),
              SwitchListTile(
                title: const Text('Подписи улиц'),
                value: names,
                onChanged: offline && glyphUrl == null
                    ? null
                    : (v) => toggle(() => names = v),
              ),
              SwitchListTile(
                title: const Text('Выделять велодорожки'),
                value: accented,
                onChanged: (v) => toggle(() => accented = v),
              ),
              ListTile(
                title: const Text('Цвет велодорожек'),
                trailing: DropdownButton<String>(
                  value: accentColor,
                  items: const [
                    DropdownMenuItem(value: '#21835e', child: Text('Зелёный')),
                    DropdownMenuItem(value: '#2866bc', child: Text('Синий')),
                    DropdownMenuItem(value: '#943ab4', child: Text('Лиловый')),
                  ],
                  onChanged: (v) {
                    if (v != null)
                      toggle(() {
                        accentColor = v;
                        accented = true;
                      });
                  },
                ),
              ),
              SwitchListTile(
                title: const Text('Мои рисунки'),
                value: own,
                onChanged: (v) => toggle(() => own = v),
              ),
              SwitchListTile(
                title: const Text('Локальный PMTiles'),
                subtitle: Text(
                  realOffline
                      ? 'Центр Челябинска (OSM). Вне зоны данных нет'
                      : 'Синтетический тестовый фрагмент',
                ),
                value: offline,
                onChanged: (v) {
                  _selectOffline(v);
                  refresh(() {});
                },
              ),
              ListTile(
                title: const Text('Другие инструменты Bhikers'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(context, '/around-me-classic');
                },
              ),
            ],
          );
        },
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final data = d;
    if (data == null || doc == null)
      return Scaffold(
        body: Center(
          child: error == null || loading
              ? const CircularProgressIndicator()
              : TextButton(
                  onPressed: () => _load(retry: true),
                  child: Text(error!),
                ),
        ),
      );
    return Scaffold(
      body: SafeArea(
        child: CommunityReferenceFrame(
          timelineEntries: error == null && !sceneEmpty && !loading
              ? communityFixtureTimeline(data)
              : const [],
          timelineAnchor: communityFixtureTimelineAnchor,
          selectedTimelineId: selectedTimelineId,
          onTimelineSelected: _timelineSelected,
          onMenu: _settings,
          showTimeline: !drawing,
          map: Stack(
            fit: StackFit.expand,
            children: [
              CommunityMapShell(
                selectedBase: accented ? 'cycle' : 'osm',
                availableBases: const {'osm', 'cycle'},
                availableLayers: data.layers.map((l) => l.id).toSet(),
                enabledLayers: visible,
                onBaseChanged: (v) {
                  accented = v == 'cycle';
                  _render(save: true);
                },
                onLayerChanged: (v, b) {
                  if (b) {
                    visible.add(v);
                  } else {
                    visible.remove(v);
                  }
                  _render(save: true);
                },
                onZoomIn: () => _zoom(1),
                onZoomOut: () => _zoom(-1),
                onDrawRoute: () {
                  drawing = true;
                  draft = [];
                  _render();
                },
                onRetry: error != null && !loading
                    ? () => _load(retry: true)
                    : _offerLocal
                    ? () => _selectOffline(true)
                    : null,
                noticeActionLabel: _offerLocal ? 'Локальная карта' : 'Повторить',
                notice:
                    error ??
                    (sceneEmpty ? 'Пока нет событий' : null) ??
                    (drawing
                        ? 'Нажимайте на карту: точек ${draft.length}'
                        : offline
                        ? realOffline
                              ? 'Офлайн: центр Челябинска · OSM · вне зоны данных нет'
                              : 'Офлайн: синтетический фрагмент Челябинска'
                        : _offerLocal
                        ? 'Онлайн-карта · при недоступности откройте локальный центр'
                        : null),
                map: ml.MapLibreMap(
                  options: ml.MapOptions(
                    initStyle: doc!,
                    initCenter: ml.Geographic(
                      lon: data.centerLonLat[0],
                      lat: data.centerLonLat[1],
                    ),
                    initZoom: zoom,
                  ),
                  onMapCreated: (c) {
                    controller = c;
                  },
                  onStyleLoaded: (_) {
                    ready = true;
                    if (focusRegionalAfterStyle && offline && realOffline) {
                      focusRegionalAfterStyle = false;
                      controller?.moveCamera(
                        center: ml.Geographic(
                          lon: data.centerLonLat[0],
                          lat: data.centerLonLat[1],
                        ),
                        zoom: regionalMapZoom,
                      ).catchError((Object error) {
                        debugPrint('Regional camera move failed: $error');
                      });
                    }
                  },
                  onEvent: _tap,
                  children: [
                    Builder(
                      builder: (context) => ml.SourceAttribution(
                        padding: EdgeInsets.fromLTRB(
                          10,
                          10,
                          10,
                          10 +
                              CommunityReferenceFrame.coveredMapBottomOf(
                                context,
                              ),
                        ),
                        keepExpanded: true,
                      ),
                    ),
                  ],
                ),
              ),
              if (drawing)
                Positioned(
                  left: 8,
                  bottom: 3,
                  child: Material(
                    color: Colors.white,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Сохранить маршрут',
                          onPressed: draft.length >= 2 ? _finish : null,
                          icon: const Icon(Icons.check),
                        ),
                        IconButton(
                          tooltip: 'Отменить рисование',
                          onPressed: () {
                            drawing = false;
                            draft = [];
                            _render();
                          },
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
