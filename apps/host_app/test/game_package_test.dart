import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:host_app/infrastructure/game_package.dart';

void main() {
  final sample = File('assets/examples/relay.zip');
  test(
    'signed ZIP, revalidation after extraction, explicit web resources only',
    () async {
      final zip = await GamePackage.decode(await sample.readAsBytes());
      expect(zip.metadata.id, 'demo.relay');
      expect(zip.html, contains('击掌'));
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      await zip.extract(dir);
      final again = await GamePackage.open(dir);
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
