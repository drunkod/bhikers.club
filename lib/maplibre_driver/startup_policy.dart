/// Initial camera and source policy. A real, bundled regional map is a safe
/// first-run default for the lab candidate only. Explicit saved choices and
/// deterministic fixture scenes always win.
const double regionalMapZoom = 13;
const int regionalMapBytes = 1039493;

({bool offline, double zoom}) initialMapView({
  required bool labCandidate,
  required bool hasRealArchive,
  required String parityScene,
  required String sceneState,
  required bool? savedOffline,
  required double fixtureZoom,
}) {
  if (parityScene.isNotEmpty) {
    return (offline: sceneState == 'offlineCached', zoom: fixtureZoom);
  }
  final offline = savedOffline ?? (labCandidate && hasRealArchive);
  return (
    offline: offline,
    zoom: offline && hasRealArchive && fixtureZoom < regionalMapZoom
        ? regionalMapZoom
        : fixtureZoom,
  );
}

/// The package build pins this regional archive and its exact bytes/hash.
/// Check length/header before selecting it as a real local basemap.
bool isBundledRegionalMap(List<int> bytes) {
  const magic = [80, 77, 84, 105, 108, 101, 115, 3]; // PMTiles v3
  if (bytes.length != regionalMapBytes) return false;
  for (var i = 0; i < magic.length; i++) {
    if (bytes[i] != magic[i]) return false;
  }
  return true;
}
