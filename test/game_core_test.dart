import 'dart:convert';
import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:test/test.dart';

import 'support/secrets.dart';

const seats = [(id: 'a', index: 0), (id: 'b', index: 2)];

void main() {
  test('duplicate, incompatible, invalid defaults and absent local assets cannot register', () {
    final registry = GameRegistry()..register(Secrets());
    expect(registry.resolve('secrets', '1.0.0').plugin, isA<Secrets>());
    expect(
      () => registry.resolve('secrets', '1.1.0'),
      throwsA(isA<GameError>()),
    );
    expect(() => registry.register(Secrets()), throwsA(isA<GameError>()));
    for (final plugin in [
      Secrets(api: 2),
      Secrets(defaults: {'bad': true}),
      Secrets(assets: {'missing.svg'}),
    ]) {
      expect(() => GameRegistry().register(plugin), throwsA(isA<GameError>()));
    }
  });
  test(
    'bound projections isolate secrets and revoke them at a single settlement',
    () {
      final rules = Secrets();
      final players = seats.toList();
      final game = GameCoordinator(
        plugin: rules,
        matchId: 'm',
        players: players,
        mode: HostMode.spectator,
        now: 100,
        random: Random(4),
      );
      addTearDown(game.dispose);
      players.clear();
      expect(game.project(playerId: 'a')['privateState'], {'secret': 'only-a'});
      for (final view in [
        game.project(),
        game.project(host: true),
        game.project(playerId: 'b'),
        game.project(playerId: 'outsider'),
      ]) {
        expect(jsonEncode(view), isNot(contains('only-a')));
      }
      expect(game.project(host: true)['hostViewState'], {'count': 0});
      expect(game.project(host: true)['privateState'], isNull);
      expect(game.project(playerId: 'b')['hostViewState'], isNull);
      final before = game.project();
      expect(
        () => game.play('b', game.phaseId, Play('reveal', {}), 101),
        throwsA(isA<GameError>()),
      );
      expect(game.project(), before);
      game.play('a', game.phaseId, Play('reveal', {}), 102);
      expect(game.project(playerId: 'a')['privateState'], isNull);
      expect(game.project()['result'], {'settlement': 1});
      expect(() => game.finish(103), throwsA(isA<GameError>()));
      expect(rules.results, 1);
    },
  );

  test(
    'disposed matches cannot project credentials or answer delayed reads',
    () {
      final game = GameCoordinator(
        plugin: Secrets(),
        matchId: 'm',
        players: seats,
        mode: HostMode.player,
        now: 0,
        random: Random(1),
      );
      game.dispose();
      expect(() => game.project(playerId: 'a'), throwsA(isA<GameError>()));
      expect(game.expire(5001), isFalse);
    },
  );

  test('seat ordering, uniqueness, range and every pause offset preserve the original budget', () {
    for (final roster in [
      seats.reversed.toList(),
      [seats.first, seats.first],
      [seats.first],
      [(id: 'a', index: 1), (id: 'a', index: 3)],
    ]) {
      expect(
        () => GameCoordinator(
          plugin: Secrets(),
          matchId: 'm',
          players: roster,
          mode: HostMode.player,
          now: 0,
          random: Random(1),
        ),
        throwsA(isA<GameError>()),
      );
    }
    final random = Random(4);
    for (final elapsed in [
      0,
      1,
      4999,
      for (var i = 0; i < 100; i++) random.nextInt(5000),
    ]) {
      final game = GameCoordinator(
        plugin: Secrets(),
        matchId: 'm',
        players: seats,
        mode: HostMode.player,
        now: 0,
        random: random,
      );
      final old = game.phaseId;
      game.pause(elapsed);
      expect(game.expire(100000), isFalse);
      game.resume(100000);
      expect(game.phaseId, isNot(old));
      expect(game.expire(104999 - elapsed), isFalse);
      expect(game.expire(105000 - elapsed), isTrue);
      expect(game.expire(105000 - elapsed), isFalse);
      expect(game.finished, isTrue);
      game.dispose();
    }
  });
}
