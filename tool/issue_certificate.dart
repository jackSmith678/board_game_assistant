import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:game_runtime/game_runtime.dart';

Future<void> main(List<String> args) async {
  if (args.length != 6) {
    stderr.writeln(
      'dart run tool/issue_certificate.dart <root-seed-file> <developer-public-key> <author> <namespace> <expiry-UTC> <output.json>',
    );
    exitCode = 64;
    return;
  }
  final end = DateTime.parse(args[4]);
  if (!args[4].endsWith('Z') || !end.isAfter(DateTime.now())) {
    throw const FormatException('截止时间必须是未来的 UTC 时间，以 Z 结尾');
  }
  final cert = DeveloperCertificate(
    args[1],
    args[2],
    args[3],
    end.millisecondsSinceEpoch ~/ 1000,
  );
  final algorithm = Ed25519();
  final root = await algorithm.newKeyPairFromSeed(
    base64Decode((await File(args[0]).readAsString()).trim()),
  );
  final signature = await algorithm.sign(cert.message, keyPair: root);
  final output = File(args[5]);
  await output.create(exclusive: true);
  await output.writeAsBytes(cert.encode(signature.bytes));
  stdout.writeln(
    'GAME_ROOT_PUBLIC_KEY=${base64Encode((await root.extractPublicKey()).bytes)}',
  );
}
