import 'dart:io';

import 'package:archive/archive.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:test/test.dart';

void main() {
  test('signed SDK sample matches independent sources byte for byte', () {
    final archive = ZipDecoder().decodeBytes(
      File('games/relay-1.0.0.zip').readAsBytesSync(),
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
