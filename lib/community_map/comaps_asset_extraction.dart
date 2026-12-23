import 'dart:io';
import 'package:path/path.dart' as p;

/// Flutter stores URI-encoded asset keys in the APK. The pinned Android
/// Agus plugin passes its input verbatim to AssetManager, and uses that
/// basename as its output filename. Keep the two identities separate:
/// the native map must be registered under its original catalogue filename.
Future<String> extractComapsAsset({
  required String asset,
  required int bytes,
  required Directory filesDirectory,
  required Future<String> Function(String) extract,
}) async {
  final rawName = p.posix.basename(asset);
  final encoded = Uri(path: asset).toString();
  final encodedName = p.posix.basename(encoded);
  final raw = File(p.join(filesDirectory.path, rawName));
  if (await raw.exists() && await raw.length() == bytes) {
    return raw.path;
  }
  if (encoded == asset) {
    final actual = File(await extract(asset));
    if (await actual.length() != bytes) {
      throw FormatException('Офлайн-карта неполная: $rawName.');
    }
    return actual.path;
  }

  // This is a generated copy of a packaged asset, not the user's saved data.
  // Never reuse a partially extracted URI-named file after an interrupted copy.
  final staged = File(p.join(filesDirectory.path, encodedName));
  if (await staged.exists() && await staged.length() != bytes) {
    await staged.delete();
  }
  try {
    final extracted = File(await extract(encoded));
    if (p.normalize(extracted.path) != p.normalize(staged.path) ||
        await extracted.length() != bytes) {
      throw FormatException('Офлайн-карта неполная: $rawName.');
    }
    // Same-directory rename publishes only a complete raw-name file.
    // The pinned CoMaps native catalogue never sees the encoded filename.
    return (await extracted.rename(raw.path)).path;
  } catch (_) {
    if (await staged.exists() && await staged.length() != bytes) {
      await staged.delete();
    }
    rethrow;
  }
}
