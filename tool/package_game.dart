import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:game_runtime/game_runtime.dart';

Future<void> main(List<String> args) async {
  if (args.length != 3) {
    stderr.writeln(
      'dart run tool/package_game.dart <game-dir> <base64-seed-file> <output.zip>',
    );
    exitCode = 64;
    return;
  }
  final files = {
    for (final name in GameManifest.files)
      name: await File('${args[0]}/$name').readAsBytes(),
  };
  final meta = GameManifest.parse(
    jsonDecode(utf8.decode(files['manifest.json']!)),
  );
  for (final entry in files.entries) {
    if (entry.value.length > GameManifest.limits[entry.key]! ||
        utf8.decode(entry.value).trim().isEmpty) {
      throw FormatException('游戏文件为空或超限', entry.key);
    }
  }
  final signer = Ed25519();
  final pair = await signer.newKeyPairFromSeed(
    base64Decode((await File(args[1]).readAsString()).trim()),
  );
  final signature = await signer.sign(
    GameManifest.message(files),
    keyPair: pair,
  );
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  archive.add(ArchiveFile.bytes(GameManifest.signature, signature.bytes));
  await File(args[2]).writeAsBytes(ZipEncoder().encode(archive));
  stdout.writeln('${meta.id} ${meta.version}');
  stdout.writeln(
    'GAME_PUBLIC_KEY=${base64Encode((await pair.extractPublicKey()).bytes)}',
  );
}
