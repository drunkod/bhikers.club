import 'dart:io';
import '../../../lib/bhikers_map_parity.dart';

void failUnless(bool ok, String hint) {
  if (!ok) throw StateError(hint);
}

Future<void> main() async {
  final d = await MapParityDataset.load((p) => File(p).readAsString());
  failUnless(d.layers.length == 11 && d.scenes.length == 11, 'catalog');
  for (final scene in d.scenes.values) {
    final expected = scene.toJson()['expected']['sourceFeatureIds'].cast<String>();
    final actual = d.inScene(scene.id).map((f) => f.id).toList();
    failUnless(actual.join(',') == expected.join(','), 'selection ${scene.id}');
  }
  failUnless(d.inScene('personal').any((f) => f.appearanceScope == 'local'), 'personal');
  final poi = d.inScene('cluster').first;
  final json = poi.toGeoJson();
  json['geometry']['coordinates'][0] = 0;
  failUnless(poi.toGeoJson()['geometry']['coordinates'][0] != 0, 'isolation');
  failUnless(MapParityDataset.collection(d.inScene('routes'))['features'].length == 4, 'routes');
  print('PASS: shared Dart loader, 11 scenarios, separate personal overlay, geometry isolation');
}
