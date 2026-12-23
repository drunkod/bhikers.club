import 'dart:typed_data';
import 'package:bhikers_club/maplibre_driver/startup_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ({bool offline, double zoom}) select({
    bool lab = true, bool real = true, bool? saved,
    String scene = '', String state = 'ready', double zoom = 9,
  }) => initialMapView(
    labCandidate: lab, hasRealArchive: real, parityScene: scene,
    sceneState: state, savedOffline: saved, fixtureZoom: zoom,
  );

  test('lab first launch with real offline archive uses valid regional zoom', () {
    expect(select(), (offline: true, zoom: 13.0));
  });
  test('explicit online or offline stored selection is never silently switched', () {
    expect(select(saved: false), (offline: false, zoom: 9.0));
    expect(select(saved: true), (offline: true, zoom: 13.0));
    expect(select(saved: true, zoom: 15), (offline: true, zoom: 15.0));
  });
  test('production and missing real archive preserve former online default', () {
    expect(select(lab: false), (offline: false, zoom: 9.0));
    expect(select(real: false), (offline: false, zoom: 9.0));
    expect(select(real: false, saved: true), (offline: true, zoom: 9.0));
  });
  test('explicit parity scenes continue to use their declared source and zoom', () {
    expect(select(scene: 'base', saved: true), (offline: false, zoom: 9.0));
    expect(select(scene: 'offline-real', state: 'offlineCached', zoom: 13,
      saved: false), (offline: true, zoom: 13.0));
    expect(select(scene: 'offline', state: 'offlineCached', real: false,
      zoom: 13), (offline: true, zoom: 13.0));
  });
  test('real bundled archive requires known length and PMTiles v3 header', () {
    final bytes = Uint8List(regionalMapBytes);
    bytes.setAll(0, [80, 77, 84, 105, 108, 101, 115, 3]);
    expect(isBundledRegionalMap(bytes), isTrue);
    bytes[7] = 2;
    expect(isBundledRegionalMap(bytes), isFalse);
    expect(isBundledRegionalMap(Uint8List(20)), isFalse);
  });
}
