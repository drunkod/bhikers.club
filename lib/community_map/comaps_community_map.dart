import 'package:agus_maps_flutter/agus_maps_flutter.dart' as agus;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:bhikers_club/bhikers_map_parity.dart';
import 'comaps_asset_extraction.dart';
import 'community_map_shell.dart';
import 'community_reference_frame.dart';
import 'community_fixture_timeline.dart';
import 'community_map_dialogs.dart';

const _regionName = 'Russia_Chelyabinsk Oblast';
const _regionPath = 'assets/comaps_parity/$_regionName.mwm';
const _regionBytes = 83387864;
const _sceneId = String.fromEnvironment(
  'BHIKERS_MAP_SCENE',
  defaultValue: 'base',
);

int _zoom(MapParityDataset dataset) =>
    dataset.scenes[_sceneId]?.leafletZoom ?? 10;

// The native bridge requires map files on disk and framework creation happens
// during surface creation. Never register files before AgusMap.onMapReady.
class ComapsCommunityMap extends StatefulWidget {
  const ComapsCommunityMap({super.key});
  @override
  State<ComapsCommunityMap> createState() => _ComapsCommunityMapState();
}

class _ComapsCommunityMapState extends State<ComapsCommunityMap> {
  late Future<MapParityDataset> _fixture;
  final _camera = agus.AgusMapController();
  String? _notice, _selectedTimelineId;
  bool _ready = false;
  bool _testFailureRetried = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _fixture = MapParityDataset.load(rootBundle.loadString);
  }

  Future<void> _onReady(MapParityDataset data) async {
    if (_loading) return;
    _loading = true;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final filesDirectory = await getApplicationSupportDirectory();
      // Registration is an engine action; merely copying a file does not register it.
      for (final (asset, bytes) in const [
        ('assets/maps/World.mwm', 53029018),
        ('assets/maps/WorldCoasts.mwm', 8505665),
        (_regionPath, _regionBytes),
      ]) {
        if (!manifest.listAssets().contains(asset)) {
          throw FormatException(
            'В сборке отсутствует ${asset.split('/').last}.',
          );
        }
        final path = await extractComapsAsset(
          asset: asset,
          bytes: bytes,
          filesDirectory: filesDirectory,
          extract: agus.extractMap,
        );
        if (!mounted) return;
        final rc = agus.registerSingleMapWithVersion(path, 260106);
        // 1 is the engine's no-op for the same already-registered version.
        if (rc != 0 && rc != 1)
          throw StateError('Регистрация ${asset.split('/').last}: код $rc');
      }
      final c = data.centerLonLat;
      _camera.moveToLocation(c[1], c[0], _zoom(data));
      if (mounted)
        setState(() {
          _ready = true;
          _notice = null;
        });
      debugPrint('[Bhikers CoMaps] Registered $_regionName (260106)');
    } catch (e) {
      if (mounted)
        setState(() {
          _ready = false;
          _notice = '$e';
        });
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<MapParityDataset>(
    future: _fixture,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(
          child: Text('Не удалось прочитать данные карты: ${snap.error}'),
        );
      }
      final data = snap.data;
      if (data == null) return const Center(child: CircularProgressIndicator());
      final center = data.centerLonLat;
      final dataState = data.scenes[_sceneId]?.dataState ?? 'ready';
      final fixtureError = dataState == 'error' && !_testFailureRetried;
      final noEvents = dataState == 'empty' || fixtureError;
      final sceneNotice = fixtureError
          ? 'Данные сообщества не загрузились'
          : dataState == 'empty'
          ? 'Пока нет событий'
          : dataState == 'offlineCached'
          ? 'Офлайн-карта Челябинска'
          : null;

      final events = {
        for (final f in data.select(const {'meetups'}))
          if (f.geometryType == 'Point') f.id: f,
      };
      return CommunityReferenceFrame(
        timelineAnchor: communityFixtureTimelineAnchor,
        timelineEntries: noEvents ? const [] : communityFixtureTimeline(data),
        selectedTimelineId: _selectedTimelineId,
        onMenu: () => Scaffold.maybeOf(context)?.openDrawer(),
        onTimelineSelected: !_ready
            ? null
            : (entry) {
                final f = events[entry.id];
                if (f == null) return;
                final xy = f.toGeoJson()['geometry']['coordinates'] as List;
                _camera.moveToLocation(
                  (xy[1] as num).toDouble(),
                  (xy[0] as num).toDouble(),
                  16,
                );
                setState(() => _selectedTimelineId = f.id);
                // This is a timeline link. There are deliberately no fake map markers.
                activateCommunityMapFeature(
                  context,
                  title: f.title,
                  summary: f.summary,
                  localPostId: f.id,
                );
              },
        map: LayoutBuilder(
          builder: (mapContext, bounds) {
            final p = MediaQuery.devicePixelRatioOf(mapContext);
            void zoom(double factor) => agus.scaleMap(
              factor,
              bounds.maxWidth * p / 2,
              bounds.maxHeight * p / 2,
              animated: true,
            );
            return CommunityMapShell(
              map: Stack(
                fit: StackFit.expand,
                children: [
                  agus.AgusMap(
                    controller: _camera,
                    initialLat: center[1],
                    initialLon: center[0],
                    initialZoom: _zoom(data),
                    onMapReady: () => _onReady(data),
                  ),
                  Positioned(
                    bottom:
                        CommunityReferenceFrame.coveredMapBottomOf(mapContext) +
                        2,
                    left: 3,
                    child: const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Colors.white70),
                        child: Text(
                          '© OpenStreetMap contributors · CoMaps',
                          style: TextStyle(fontSize: 10, color: Colors.black87),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              selectedBase: 'osm',
              availableBases: _ready ? const {'osm'} : const {},
              enabledLayers: const {},
              availableLayers:
                  const {}, // v0.1.17 has no projected map overlays.
              onBaseChanged: (_) {},
              onLayerChanged: (_, __) {},
              onZoomIn: _ready ? () => zoom(2) : null,
              onZoomOut: _ready ? () => zoom(0.5) : null,
              notice: _notice ?? sceneNotice,
              onRetry: _notice != null
                  ? () => _onReady(data)
                  : fixtureError
                  ? () {
                      setState(() {
                        _testFailureRetried = true;
                        _fixture = MapParityDataset.load(rootBundle.loadString);
                      });
                    }
                  : null,
            );
          },
        ),
      );
    },
  );
}
