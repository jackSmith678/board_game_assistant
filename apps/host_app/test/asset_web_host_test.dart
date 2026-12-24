import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_common/game_common.dart';
import 'package:host_app/infrastructure/asset_web_host.dart';
import 'package:shelf/shelf.dart';

class _EmptyPlayerBundle extends CachingAssetBundle {
  int reads = 0;

  @override
  Future<ByteData> load(String key) async {
    expect(key, 'AssetManifest.bin');
    reads++;
    return const StandardMessageCodec().encodeMessage(<String, Object?>{})!;
  }
}

void main() {
  final files = {
    'index.html': utf8.encode('<h1>同桌</h1>'),
    'app.js': utf8.encode('local()'),
    'style.css': utf8.encode('body{}'),
    'dice.svg': utf8.encode('<svg/>'),
  };
  final web = AssetWebHost(files);
  test('missing entry reports a catchable failure on first load and cached retries', () async {
    final bundle = _EmptyPlayerBundle();
    for (var attempt = 0; attempt < 3; attempt++) {
      await expectLater(
        AssetWebHost.load(bundle),
        throwsA(
          isA<AppFailure>().having(
            (error) => error.code,
            'code',
            FailureCode.invalidBundle,
          ),
        ),
      );
    }
    expect(bundle.reads, 1);
  });
  Response get(
    String path, {
    String accept = 'text/html',
    String method = 'GET',
  }) => web.handle(
    Request(method, Uri.parse('http://host$path'), headers: {'accept': accept}),
  );
  test(
    'serves bytes, correct MIME, local-only policy and browser navigation',
    () async {
      expect(await get('/').readAsString(), '<h1>同桌</h1>');
      expect(await get('/guide/nested').readAsString(), '<h1>同桌</h1>');
      expect(get('/guide/nested', accept: '*/*').statusCode, 404);
      expect(get('/app.js?v=2').mimeType, 'text/javascript');
      expect(get('/style.css').mimeType, 'text/css');
      expect(get('/dice.svg').mimeType, 'image/svg+xml');
      expect(
        get('/').headers['content-security-policy'],
        contains("default-src 'self'"),
      );
      expect(get('/').headers['cache-control'], 'no-store');
      expect(get('/', method: 'POST').statusCode, 405);
    },
  );
  test('no SPA fallback on reserved routes or suspicious paths', () {
    for (final path in [
      '/api',
      '/api/health',
      '/ws',
      '/ws/fake',
      '/missing.js',
      '/nested/dice.svg',
      '/bad%2Fname',
      '/a%5Cb',
      '/.env',
      '/x%252Fy',
    ]) {
      expect(get(path).statusCode, 404, reason: path);
    }
  });
  test('fails closed when the entry is absent, empty or names are unsafe', () {
    for (final input in [
      <String, List<int>>{},
      {...files, 'index.html': <int>[]},
      {
        ...files,
        '../foo.js': [1],
      },
      {
        ...files,
        'secret.txt': [1],
      },
    ]) {
      expect(() => AssetWebHost(input), throwsA(isA<AppFailure>()));
    }
  });
  test('a missing referenced file fails the in-app check', () async {
    final missing = AssetWebHost({
      ...files,
      'index.html': utf8.encode('<script src="/absent.js"></script>'),
    });
    await expectLater(missing.check(), throwsA(isA<AppFailure>()));
  });
  testWidgets(
    'Flutter embeds the actual player dist and the handler reads it',
    (tester) async {
      expect(await checkBundledPlayer(), greaterThanOrEqualTo(4));
    },
  );
}
