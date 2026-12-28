import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:test/test.dart';

const manifest = {
  'id': 'demo.relay',
  'version': '1.0.0',
  'sdkVersion': '1.0',
  'name': '击掌',
  'author': '同桌',
  'description': '按顺序击掌',
  'minPlayers': 2,
  'maxPlayers': 10,
  'minutes': 1,
  'entry': {'server': 'server/main.js', 'web': 'web/index.html'},
};
void main() {
  test('test marker is applied once and leaves the game identity intact', () {
    final marked = {...manifest, 'testBuild': true};
    expect(GameManifest.parse(manifest).name, '击掌');
    expect(GameManifest.parse(marked).name, '击掌（测试版）');
    expect(GameManifest.parse(marked, testSigner: true).name, '击掌（测试版）');
    expect(GameManifest.parse(marked).id, manifest['id']);
    expect(
      () => GameManifest.parse({...manifest, 'testBuild': 'true'}),
      throwsFormatException,
    );
  });
  test('SDK rejects unsupported or unsafe packages', () {
    expect(GameManifest.parse(manifest).id, 'demo.relay');
    for (final patch in [
      {'id': '../foo'},
      {'id': 'quiz_original'},
      {'minPlayers': 1},
      {'maxPlayers': 11},
      {'version': '1.2'},
      {'sdkVersion': '2.0'},
      {
        'entry': {'server': 'web/index.html'},
      },
      {
        'permissions': ['network'],
      },
    ]) {
      expect(
        () => GameManifest.parse({...manifest, ...patch}),
        throwsFormatException,
      );
    }
  });
  test('script projections are seat-scoped, failed transitions do not commit; timeout failure ends safely', () {
    final plugin = ScriptGame(GameManifest.parse(manifest), (input) {
      if (input['kind'] == 'start') {
        return {
          'state': {'secret': 9},
          'public': {'count': 0},
          'private': {
            'a': {'word': 'A'},
            'b': {'word': 'B'},
          },
          'phase': 'turn',
          'durationMs': 5000,
        };
      }
      expect(input['state'], {'secret': 9});
      if (input['kind'] == 'play') {
        expect(input['playerId'], 'a');
        if (input['type'] == 'refuse') return {'error': 'INVALID_ACTION'};
        return {
          'state': {},
          'public': {},
          'private': {'c': {}},
          'phase': 'turn',
        };
      }
      throw StateError('secret');
    });
    final game = GameCoordinator(
      plugin: plugin,
      matchId: 'm',
      players: [(id: 'a', index: 0), (id: 'b', index: 1)],
      mode: HostMode.player,
      now: 100,
      random: Random(1),
    );
    addTearDown(game.dispose);
    final before = game.project(playerId: 'a');
    expect(before['privateState'], {'word': 'A'});
    expect(before.toString(), isNot(contains('secret')));
    expect(game.project(playerId: 'b')['privateState'], {'word': 'B'});
    expect(game.project(host: true)['privateState'], isNull);
    for (final type in ['refuse', 'bad']) {
      expect(
        () => game.play('a', game.phaseId, Play(type, {}), 110),
        throwsA(isA<GameError>()),
      );
      expect(game.project(playerId: 'a'), before);
    }
    expect(game.expire(5100), isTrue);
    expect(game.finished, isTrue);
    expect(game.project()['result'], {'aborted': true});
  });
}
