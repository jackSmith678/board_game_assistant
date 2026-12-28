import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:host_app/infrastructure/game_package.dart';

// Test only. Route approved HTTPS requests to a local response fixture.
class _Transport implements HttpClient {
  _Transport(this.client, this.port);
  final HttpClient client;
  final int port;

  @override
  Future<HttpClientRequest> getUrl(Uri url) {
    expect(url.origin, 'https://packages.invalid');
    return client.getUrl(Uri.http('127.0.0.1:$port', url.path));
  }

  @override
  void close({bool force = false}) => client.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isSetter) return null;
    return super.noSuchMethod(invocation);
  }
}

void main() {
  final sample = File('../../games/relay-1.0.0.zip');
  test(
    'signed ZIP, revalidation after extraction, explicit web resources only',
    () async {
      final zip = await GamePackage.decode(await sample.readAsBytes());
      expect(zip.metadata.id, 'demo.relay');
      expect(zip.metadata.name, '击掌接力（测试版）');
      final update = await GamePackage.decode(
        await File('../../games/relay-1.0.1.zip').readAsBytes(),
      );
      expect(update.metadata.name, zip.metadata.name);
      expect(zip.html, contains('击掌'));
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      await zip.extract(dir);
      final again = await GamePackage.open(dir);
      expect(again.metadata.name, zip.metadata.name);
      expect(again.html, zip.html);
      await File('${dir.path}/server/main.js').writeAsString('bad');
      await expectLater(GamePackage.open(dir), throwsFormatException);
    },
  );
  test('tampering, unsigned scripts, extra paths, unsafe names, invalid data and sizes fail closed', () async {
    final source = ZipDecoder().decodeBytes(await sample.readAsBytes());
    for (final change in [
      'server/main.js',
      '../game',
      'web/extra.html',
      'signature.ed25519',
      'web/index.html',
    ]) {
      final archive = Archive();
      for (final file in source) {
        if (file.name != change) {
          archive.add(ArchiveFile.bytes(file.name, file.content));
        }
      }
      if (change != 'signature.ed25519') {
        archive.add(
          ArchiveFile.bytes(
            change,
            change == 'web/index.html'
                ? List.filled(2100000, 32)
                : utf8.encode('changed'),
          ),
        );
      }
      await expectLater(
        GamePackage.decode(ZipEncoder().encode(archive)),
        throwsFormatException,
      );
    }
    await expectLater(GamePackage.decode([0, 1]), throwsFormatException);
    await expectLater(
      GamePackage.decode(List.filled(GamePackage.maxBytes + 1, 0)),
      throwsFormatException,
    );
    expect(GameManifest.files, hasLength(3));
  });
  test(
    'link install verifies the original bytes and never follows redirects',
    () async {
      final bytes = await sample.readAsBytes();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final paths = <String>[];
      server.listen((request) async {
        paths.add(request.uri.path);
        final response = request.response;
        if (request.uri.path == '/redirect') {
          response.statusCode = 302;
          response.headers.set('location', '/game.zip');
        } else {
          response.add(request.uri.path == '/game.zip' ? bytes : [1, 2, 3]);
        }
        await response.close();
      });
      final clients = List.generate(3, (_) => HttpClient());
      await HttpOverrides.runZoned(
        () async {
          final game = await GamePackage.download(
            'https://packages.invalid/game.zip',
          );
          expect(game.metadata.id, 'demo.relay');
          for (final path in ['redirect', 'bad.zip']) {
            await expectLater(
              GamePackage.download('https://packages.invalid/$path'),
              throwsFormatException,
            );
          }
        },
        createHttpClient: (_) => _Transport(clients.removeLast(), server.port),
      );
      expect(paths, ['/game.zip', '/redirect', '/bad.zip']);
    },
  );
  test(
    'only explicit credential-free https download links are accepted',
    () async {
      for (final url in [
        'http://example.com',
        'file:///zip',
        'https://u:p@example.com/',
        'https://example.com/#token',
        'abc',
      ]) {
        await expectLater(GamePackage.download(url), throwsFormatException);
      }
    },
  );
}
