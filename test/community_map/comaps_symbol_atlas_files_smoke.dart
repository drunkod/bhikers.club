import 'dart:io';
import 'dart:typed_data';
import '../../lib/community_map/comaps_symbol_atlas_files.dart';

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('comaps-atlas-smoke-');
  try {
    final map = File('${dir.path}/World.mwm');
    final settings = File('${dir.path}/settings.ini');
    await map.writeAsString('keep map');
    await settings.writeAsString('keep settings');
    final paths = comapsAtlasPaths.toList();
    check(paths.length == 24 && paths.toSet().length == 24, 'exact 24 paths');
    Future<Uint8List> load(String asset) async {
      final path = asset.replaceFirst('assets/comaps_data/', '');
      if (!paths.contains(path)) throw StateError('unapproved asset');
      return Uint8List.fromList([1, 2, 3, 4]);
    }

    await repairComapsSymbolAtlasFiles(dir.path, load);
    for (final path in paths) {
      final f = File('${dir.path}/$path');
      check(
        await f.exists() && (await f.readAsBytes()).join(',') == '1,2,3,4',
        'restored $path',
      );
    }
    final good = File('${dir.path}/${paths.first}');
    await good.setLastModified(DateTime.utc(2000));
    final priorTime = await good.lastModified();
    final corrupt = File('${dir.path}/${paths[1]}');
    await corrupt.writeAsBytes([9, 9, 9, 9]); // same-length mismatch
    await File('${dir.path}/${paths[2]}').delete();
    await repairComapsSymbolAtlasFiles(dir.path, load);
    check(await good.lastModified() == priorTime, 'unchanged matching file');
    check(
      (await corrupt.readAsBytes()).join(',') == '1,2,3,4',
      'repair same-length mismatch',
    );
    check(await File('${dir.path}/${paths[2]}').exists(), 'repair missing');
    check(await map.readAsString() == 'keep map', 'preserve MWM');
    check(
      await settings.readAsString() == 'keep settings',
      'preserve settings',
    );
    check(
      !await dir
          .list(recursive: true)
          .any((f) => f.path.contains('.bhikers-atlas-')),
      'no staging leftovers',
    );
    print(
      'PASS: 24 exact paths, missing and same-length repair, idempotency, MWM/settings retained, clean staging',
    );
  } finally {
    await dir.delete(recursive: true);
  }
}
