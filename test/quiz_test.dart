import 'dart:convert';
import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:test/test.dart';

void main() {
  final denied = throwsA(isA<GameError>());
  late GameCoordinator game;
  var now = 1000;
  void start(int count, {HostMode mode = HostMode.spectator}) {
    game = GameCoordinator(
      plugin: const Quiz(),
      matchId: 'quiz',
      mode: mode,
      players: [for (var i = 0; i < count; i++) (id: 'p$i', index: i)],
      now: now,
      random: Random(42),
    );
    addTearDown(game.dispose);
  }

  Fields board() => game.project()['publicState'] as Fields;
  Fields? own(String id) =>
      game.project(playerId: id)['privateState'] as Fields?;
  Fields result() => game.project()['result'] as Fields;
  void answer(String who, Object? index) =>
      game.play(who, game.phaseId, Play('answer', {'index': index}), ++now);
  void timeout() {
    now = game.deadline!;
    expect(game.expire(now), isTrue);
  }

  int correct() {
    final question = questions.singleWhere(
      (q) => q.prompt == board()['prompt'],
    );
    return (board()['choices'] as List).indexOf(
      question.choices[question.answer],
    );
  }

  test(
    'catalog projects manifests, rejects disabled versions and exposes options',
    () {
      final registry = GameRegistry()
        ..register(const Undercover())
        ..register(const Quiz());
      expect(registry.games.map((g) => g.metadata.name), ['词间暗号', '五题小赛']);
      final m = registry.games.first.metadata;
      expect(m.options['theme']!.choices, Undercover.themes);
      expect(m.rules, isNotEmpty);
      expect(jsonDecode(jsonEncode(m.manifest))['reconnect'], isTrue);
      registry.setEnabled(m.id, m.version, false);
      expect(() => registry.resolve(m.id, m.version), denied);
      expect(registry.games.first.enabled, isFalse);
      registry.setEnabled(m.id, m.version, true);
      expect(registry.resolve(m.id, m.version).enabled, isTrue);
    },
  );
  test('five distinct questions, correct scoring and ties in both modes at either seat limit', () {
    for (final n in [1, 11]) {
      expect(() => start(n), denied);
    }
    for (final mode in HostMode.values) {
      for (final n in [2, 10]) {
        start(n, mode: mode);
        final seen = <Object?>{};
        for (var i = 1; i <= 5; i++) {
          expect(board()['number'], i);
          expect(game.deadline, now + 20000);
          expect(seen.add(board()['prompt']), isTrue);
          final index = correct();
          for (var j = 0; j < n; j++) {
            answer('p$j', j < 2 ? index : (index + 1) % 4);
          }
          expect(board()['correctIndex'], index);
          if (i != 5) {
            expect(game.project()['phase'], 'reveal');
            expect(game.deadline, now + 4000);
            expect(() => answer('p0', 0), denied);
            timeout();
          }
        }
        expect(result()['winnerIds'], ['p0', 'p1']);
        expect(result()['best'], 5);
        expect((board()['scores'] as Map)['p0'], 5);
        if (n > 2) expect((board()['scores'] as Map)['p2'], 0);
        expect(own('p0'), isNull);
      }
    }
  });
  test('one private answer per player, no early key, deadline fixed and stale actions rejected', () {
    start(3);
    final phase = game.phaseId, due = game.deadline;
    for (final i in [-1, 4, 1.5, null, '1']) {
      expect(() => answer('p0', i), denied);
    }
    expect(
      () => game.play(
        'p0',
        phase,
        const Play('answer', {'index': 0, 'spoof': 1}),
        ++now,
      ),
      denied,
    );
    expect(() => game.play('p0', phase, const Play('vote', {}), ++now), denied);
    expect(() => answer('p9', 0), denied);
    answer('p0', correct());
    expect(game.deadline, due);
    expect(game.phaseId, phase);
    expect(own('p0')!['selected'], correct());
    expect(own('p1')!['selected'], isNull);
    expect(game.project(host: true)['privateState'], isNull);
    expect(
      jsonEncode(game.project(host: true)),
      isNot(contains('correctIndex')),
    );
    expect((board()['scores'] as Map)['p0'], 0);
    expect(() => answer('p0', 0), denied);
    now = due!;
    expect(
      () => game.play('p1', phase, const Play('answer', {'index': 0}), now),
      denied,
    );
    timeout();
    expect(board()['scores'], {'p0': 1, 'p1': 0, 'p2': 0});
    timeout();
    expect(own('p0')!['selected'], isNull);
    expect(
      () => game.play('p1', phase, const Play('answer', {'index': 0}), now),
      denied,
    );
  });
  test('exits unfreeze answer collection, remove scores, leave one eligible player and abort when empty', () {
    start(3);
    answer('p0', correct());
    game.depart({'p1'}, ++now);
    expect(game.project()['phase'], 'question');
    game.pause(now);
    game.depart({'p2'}, ++now);
    game.resume(now += 500);
    expect(game.project()['phase'], 'reveal');
    expect(board()['scores'], {'p0': 1});
    while (game.deadline != null) {
      timeout();
    }
    expect(result()['winnerIds'], ['p0']);
    start(3);
    timeout();
    game.depart({'p0'}, ++now);
    final due = game.deadline;
    game.depart({'p1'}, ++now);
    expect(game.deadline, due);
    game.depart({'p2'}, ++now);
    expect(result()['reason'], 'empty');
    start(2);
    game.finish(now);
    expect(result()['reason'], 'host');
    expect(board().containsKey('correctIndex'), isFalse);
  });
}
