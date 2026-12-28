import 'dart:convert';
import 'dart:typed_data';

import 'package:host_app/infrastructure/game_package.dart';
import 'package:host_app/infrastructure/local_library.dart';

Uint8List fixtureBytes() {
  const raw = String.fromEnvironment('TEST_GAME');
  if (raw.isEmpty) {
    throw StateError('Supply TEST_GAME as described in docs/game_sdk.md');
  }
  return base64Decode(raw);
}

Future<void> installFixture(LocalLibrary lib) async {
  final game = await GamePackage.decode(fixtureBytes());
  final id = game.metadata.id;
  if (lib.games.any((g) => g.metadata.id == id)) {
    await lib.enable(id, true);
    await lib.select(id);
  } else {
    await lib.installGame(game);
  }
}
