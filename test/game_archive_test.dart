import 'dart:io';

import 'package:archive/archive.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:test/test.dart';

void main() {
  test('bundled game content matches independent sources byte for byte', () {
    final archive = ZipDecoder().decodeBytes(
      File('apps/host_app/assets/examples/relay.zip').readAsBytesSync(),
      verify: true,
    );
    expect(
      archive.files.map((f) => f.name),
      unorderedEquals(GameManifest.limits.keys),
    );
    for (final name in GameManifest.files) {
      expect(
        archive.findFile(name)!.content,
        File('games/relay/$name').readAsBytesSync(),
        reason: name,
      );
    }
  });
}
