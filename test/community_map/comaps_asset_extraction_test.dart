import 'dart:io';
import 'package:bhikers_club/community_map/comaps_asset_extraction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  const logical = 'assets/comaps_parity/Russia_Chelyabinsk Oblast.mwm';
  const encoded = 'assets/comaps_parity/Russia_Chelyabinsk%20Oblast.mwm';
  late Directory files;
  late List<String> calls;

  setUp(() async {
    files = await Directory.systemTemp.createTemp('comaps-extraction-test-');
    calls = [];
  });
  tearDown(() async => files.delete(recursive: true));

  Future<String> nativeExtract(String key) async {
    calls.add(key);
    // Exact behavior of pinned Android plugin: copy using encoded key, reuse
    // any existing output named after that key, regardless of partial length.
    if (key == logical) throw const FileSystemException('asset not found');
    final file = File(p.join(files.path, p.posix.basename(key)));
    if (!await file.exists()) await file.writeAsBytes([1, 2, 3]);
    return file.path;
  }

  Future<String> region() => extractComapsAsset(
    asset: logical, bytes: 3, filesDirectory: files, extract: nativeExtract,
  );

  test('encoded APK key yields exact native catalogue filename', () async {
    final result = await region();
    expect(calls, [encoded]);
    expect(p.basename(result), 'Russia_Chelyabinsk Oblast.mwm');
    expect(await File(result).readAsBytes(), [1, 2, 3]);
    expect(await File(p.join(files.path, p.posix.basename(encoded))).exists(),
      isFalse);
    expect(await region(), result);
    expect(calls, [encoded]); // no duplicate copy after reload/update
  });

  test('partial earlier encoded copy is replaced before registration', () async {
    final partial = File(p.join(files.path, p.posix.basename(encoded)));
    await partial.writeAsBytes([1]);
    final result = await region();
    expect(await File(result).length(), 3);
    expect(await partial.exists(), isFalse);
  });

  test('failed partial extraction does not publish regional map', () async {
    final staged = File(p.join(files.path, p.posix.basename(encoded)));
    await expectLater(extractComapsAsset(
      asset: logical, bytes: 3, filesDirectory: files,
      extract: (key) async {
        await staged.writeAsBytes([1]);
        throw const FileSystemException('copy interrupted');
      },
    ), throwsA(isA<FileSystemException>()));
    expect(await staged.exists(), isFalse);
    expect(await File(p.join(files.path, p.posix.basename(logical))).exists(),
      isFalse);
    expect(await File(await region()).length(), 3);
  });

  test('World assets retain their ordinary unencoded lookup', () async {
    final result = await extractComapsAsset(
      asset: 'assets/maps/World.mwm', bytes: 3, filesDirectory: files,
      extract: nativeExtract,
    );
    expect(calls, ['assets/maps/World.mwm']);
    expect(p.basename(result), 'World.mwm');
  });
}
