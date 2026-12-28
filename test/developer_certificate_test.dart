import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:test/test.dart';

void main() {
  test('official issuance, developer packaging, Flutter loader and disk revalidation', () async {
    final tmp = await Directory.systemTemp.createTemp();
    addTearDown(() => tmp.delete(recursive: true));
    final d = tmp.path;
    Future<String> seed(String name) async {
      final pair = await Ed25519().newKeyPair();
      await File('$d/$name')
          .writeAsString(base64Encode(await pair.extractPrivateKeyBytes()));
      return base64Encode((await pair.extractPublicKey()).bytes);
    }

    final root = await seed('root'), dev = await seed('dev');
    Future<void> run(List<String> args) async {
      final result = await Process.run(Platform.resolvedExecutable, args);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    }

    await run([
      'tool/issue_certificate.dart',
      '$d/root',
      dev,
      '同桌 · SDK 示例',
      'demo',
      '2099-01-01T00:00:00Z',
      '$d/cert',
    ]);
    await run([
      'tool/package_game.dart',
      'games/relay',
      '$d/dev',
      '$d/game.zip',
      '$d/cert',
      '--test',
    ]);
    await run([
      '-DGAME_ROOT_PUBLIC_KEY=$root',
      'apps/host_app/test/support/check_certificate.dart',
      d,
    ]);
  });
  test(
    'authorization binds author, namespace boundary and exclusive expiry',
    () {
      final game = GameManifest.parse(
        jsonDecode(File('games/relay/manifest.json').readAsStringSync()),
      );
      final now = DateTime.utc(2030);
      final expiry = now.millisecondsSinceEpoch ~/ 1000;
      void check(String author, String prefix, int end) => DeveloperCertificate(
        base64Encode(List.filled(32, 1)),
        author,
        prefix,
        end,
      ).check(game, now);
      check(game.source, 'demo', expiry + 1);
      expect(
        () => check(game.source, 'dem', expiry + 1),
        throwsFormatException,
      );
      expect(() => check('other', 'demo', expiry + 1), throwsFormatException);
      expect(() => check(game.source, 'demo', expiry), throwsFormatException);
    },
  );
}
