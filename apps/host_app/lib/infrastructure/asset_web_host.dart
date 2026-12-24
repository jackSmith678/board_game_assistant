import 'package:flutter/services.dart';
import 'package:game_common/game_common.dart';
import 'package:shelf/shelf.dart';

/// Only files from the packaged Flutter manifest are addressable.
final class AssetWebHost {
  static const _prefix = 'assets/player_web/';
  static const _mime = {
    'html': 'text/html; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'svg': 'image/svg+xml',
    'png': 'image/png',
    'webp': 'image/webp',
    'woff2': 'font/woff2',
  };
  static final _filename = RegExp(
    r'^[a-z0-9_][\w.-]*\.(js|css|svg|png|webp|woff2)$',
  );
  static final _route = RegExp(r'^[A-Za-z0-9_-]+$');
  static const _invalid = AppFailure(FailureCode.invalidBundle);

  AssetWebHost(Map<String, List<int>> files)
    : _files = Map.unmodifiable(files) {
    if (!_files.containsKey('index.html')) throw _invalid;
    for (final entry in _files.entries) {
      if (entry.value.isEmpty ||
          (entry.key != 'index.html' && !_filename.hasMatch(entry.key))) {
        throw _invalid;
      }
    }
  }
  final Map<String, List<int>> _files;

  static Future<AssetWebHost> load(AssetBundle bundle) async {
    // A cached manifest uses SynchronousFuture. Normalize it so a validation
    // error on retry cannot fire before the caller attaches its error handler.
    final manifest = await Future<AssetManifest>.value(
      AssetManifest.loadFromAssetBundle(bundle),
    );
    final files = <String, List<int>>{};
    for (final key in manifest.listAssets().where(
      (k) => k.startsWith(_prefix),
    )) {
      final data = await bundle.load(key);
      files[key.substring(_prefix.length)] = Uint8List.sublistView(data);
    }
    return AssetWebHost(files);
  }

  Response handle(Request request) {
    if (request.method != 'GET') {
      return Response(405, headers: {'allow': 'GET'});
    }
    final path = request.url.path;
    final parts = request.url.pathSegments;
    if (parts.isNotEmpty && const {'api', 'ws'}.contains(parts.first)) {
      return Response.notFound('');
    }
    final navigation =
        (request.headers['accept'] ?? '').contains('text/html') &&
        parts.every(_route.hasMatch);
    final key = path.isEmpty || navigation ? 'index.html' : path;
    final bytes = _files[key];
    if (bytes == null) return Response.notFound('');
    return Response.ok(
      bytes,
      headers: {
        'content-type': _mime[key.split('.').last]!,
        'cache-control': 'no-store',
        'x-content-type-options': 'nosniff',
        'content-security-policy': "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'",
      },
    );
  }

  /// Exercise the same handler as the future HTTP mount, without a listener.
  Future<int> check() async {
    final uri = Uri.parse('http://localhost/');
    final html = await handle(Request('GET', uri)).readAsString();
    final refs = RegExp(r'''(?:src|href)=["']/([^"'?#]+)["']''')
        .allMatches(html)
        .map((m) => m[1]!)
        .toSet();
    if (!refs.any((name) => name.endsWith('.js')) ||
        !refs.every(_files.containsKey)) {
      throw _invalid;
    }
    for (final key in _files.keys) {
      final response = handle(Request('GET', uri.resolve(key)));
      if (response.statusCode != 200 || (await response.read().first).isEmpty) {
        throw _invalid;
      }
    }
    return _files.length;
  }
}

Future<int> checkBundledPlayer() async {
  final host = await AssetWebHost.load(rootBundle);
  return host.check();
}
