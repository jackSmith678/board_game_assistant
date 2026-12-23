import 'package:flutter/services.dart';

Future<Map<String, List<int>>> loadWebFiles() async {
  const prefix = 'assets/web/';
  final files = <String, List<int>>{};
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  for (final key in manifest.listAssets().where(
    (key) => key.startsWith(prefix),
  )) {
    final name = key.substring(prefix.length);
    if (name.contains('/')) continue;
    final data = await rootBundle.load(key);
    files[name] = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
  }
  return files;
}
