import 'dart:io';
import 'dart:typed_data';

/// The matched, compiled CoMaps resources in the Android candidate.
const comapsAtlasDensities = [
  'mdpi',
  'hdpi',
  'xhdpi',
  'xxhdpi',
  'xxxhdpi',
  '6plus',
];
const comapsAtlasThemes = ['light', 'dark'];

Iterable<String> get comapsAtlasPaths sync* {
  for (final density in comapsAtlasDensities) {
    for (final theme in comapsAtlasThemes) {
      yield 'symbols/$density/$theme/symbols.sdf';
      yield 'symbols/$density/$theme/symbols.png';
    }
  }
}

/// Compare complete packaged bytes. Publish changed app-owned files only,
/// atomically in their own directory; never clear maps or user settings.
/// The engine must not initialize until this awaited repair completes.
Future<void> repairComapsSymbolAtlasFiles(
  String dataPath,
  Future<Uint8List> Function(String) loadAsset,
) async {
  for (final relative in comapsAtlasPaths) {
    final expected = await loadAsset('assets/comaps_data/$relative');
    if (expected.isEmpty)
      throw FormatException('Empty CoMaps atlas: $relative');
    final file = File('$dataPath/$relative');
    if (await file.exists() && await file.length() == expected.length) {
      final actual = await file.readAsBytes();
      var same = true;
      for (var i = 0; i < expected.length; i++) {
        if (actual[i] != expected[i]) {
          same = false;
          break;
        }
      }
      if (same) continue;
    }
    await file.parent.create(recursive: true);
    final staging = await file.parent.createTemp('.bhikers-atlas-');
    try {
      final candidate = File('${staging.path}/resource');
      await candidate.writeAsBytes(expected, flush: true);
      await candidate.rename(file.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
