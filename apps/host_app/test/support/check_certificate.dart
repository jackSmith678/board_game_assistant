import 'dart:io';

import 'package:host_app/infrastructure/game_package.dart';

Future<void> main(List<String> args) async {
  final dir = Directory(args.single);
  final game = await GamePackage.decode(
    await File('${dir.path}/game.zip').readAsBytes(),
  );
  if (!game.certified) throw StateError('Missing certificate');
  if (game.metadata.name != '击掌接力（测试版）') throw StateError('Missing test label');
  await game.extract(dir);
  final loaded = await GamePackage.open(dir);
  if (loaded.publisher != game.publisher || !loaded.certified) {
    throw StateError('Publisher changed');
  }
  final cert = File('${dir.path}/developer.json');
  await cert.writeAsString(
    (await cert.readAsString()).replaceFirst('"demo"', '"other"'),
  );
  try {
    await GamePackage.open(dir);
  } on FormatException catch (error) {
    if (error.message.contains('未验证') && error.message.contains('证书无效')) return;
    rethrow;
  }
  throw StateError('Invalid certificate accepted');
}
