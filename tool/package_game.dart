import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:game_runtime/game_runtime.dart';

Future<void> main(List<String> arguments) async {
  final args = arguments.toList();
  final testBuild = args.remove('--test');
  if (args.length != 3 && args.length != 4) {
    stderr.writeln(
      'dart run tool/package_game.dart <game-dir> <base64-seed-file> <output.zip> [developer.json] [--test]',
    );
    exitCode = 64;
    return;
  }
  final files = {
    for (final name in GameManifest.files)
      name: await File('${args[0]}/$name').readAsBytes(),
  };
  final Object? manifest = jsonDecode(utf8.decode(files['manifest.json']!));
  if (testBuild && manifest is Map<String, dynamic>) {
    manifest['testBuild'] = true;
    files['manifest.json'] = utf8.encode(jsonEncode(manifest));
  }
  final meta = GameManifest.parse(manifest);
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
  if (args.length == 4) {
    final bytes = await File(args[3]).readAsBytes();
    final (certificate, _) = DeveloperCertificate.decode(bytes);
    certificate.check(meta, DateTime.now());
    if (certificate.key !=
        base64Encode((await pair.extractPublicKey()).bytes)) {
      throw const FormatException('签名密钥与开发者证书不匹配');
    }
    files[DeveloperCertificate.path] = bytes;
  }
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
