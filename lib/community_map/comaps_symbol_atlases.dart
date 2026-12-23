import 'package:flutter/services.dart';
import 'comaps_symbol_atlas_files.dart';

/// The pinned Agus extractor skips an existing data tree on upgrade.
/// Refresh the strictly enumerated atlas paths before native init.
Future<void> refreshComapsSymbolAtlases(String dataPath) =>
    repairComapsSymbolAtlasFiles(dataPath, (asset) async {
      final bytes = await rootBundle.load(asset);
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    });
