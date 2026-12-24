import 'dart:convert';
import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:test/test.dart';

Matcher denied(String code) =>
    throwsA(isA<GameError>().having((e) => e.code, 'code', code));
void main() {
  const rules = Undercover();
  late GameCoordinator game;
  var now = 100;
  void start(
    int count, {
    HostMode mode = HostMode.spectator,
    int seed = 1,
    Fields options = const {},
  }) {
    game = GameCoordinator(
      plugin: rules,
      matchId: 'table',
      mode: mode,
      players: [for (int i = 0; i < count; i++) (id: 'p$i', index: 2 * i)],
      now: now,
      random: Random(seed),
      options: options,
    );
    addTearDown(game.dispose);
  }

  setUp(() => now = 100);
  Fields pub() => game.project()['publicState'] as Fields;
  Fields? own(String id) =>
      game.project(playerId: id)['privateState'] as Fields?;
  Fields result() => game.project()['result'] as Fields;
  List<String> live() => (pub()['aliveIds'] as List).cast<String>();
  String spy() => live().singleWhere((id) => own(id)!['role'] == 'spy');
  void play(String id, String type, [Fields params = const {}]) =>
      game.play(id, game.phaseId, Play(type, params), ++now);
  void describeAll() {
    for (var i = 0; game.project()['phase'] == 'describe' && i < 10; i++) {
      play(pub()['speakerId'] as String, 'describe', {'text': '提示 $i'});
    }
    expect(game.project()['phase'], 'vote');
  }

  void vote(String from, String to) =>
      play(from, 'vote', {'targetPlayerId': to});
  void remove(String target) {
    for (final id in live()) {
      if (id == target) {
        play(id, 'abstain');
      } else {
        vote(id, target);
      }
    }
  }

  void tie() {
    vote('p0', 'p1');
    vote('p1', 'p0');
    vote('p2', 'p1');
    vote('p3', 'p0');
  }

  test('registry, valid themes, controlled draws and all seat counts in both modes', () {
    final registry = GameRegistry()..register(rules);
    expect(
      registry.resolve('undercover_original', '1.0.0').plugin,
      same(rules),
    );
    for (final n in [2, 11]) {
      expect(() => start(n), denied('INVALID_STATE'));
    }
    for (final options in [
      {'theme': 'unknown'},
      {'spy': 'p0'},
      {'theme': 123},
    ]) {
      expect(() => start(4, options: options), denied('INVALID_ACTION'));
    }
    expect(
      () => rules.validateOptions({'theme': 'all'}, '0.9.0'),
      denied('INVALID_ACTION'),
    );
    final assignments = <String>{};
    for (final mode in HostMode.values) {
      for (int n = 3; n <= 10; n++) {
        start(n, mode: mode, seed: n);
        final hidden = spy();
        assignments.add(hidden);
        final word = own(hidden)!['word'];
        expect(
          live()
              .where((id) => id != hidden)
              .map((id) => own(id)!['word'])
              .toSet(),
          hasLength(1),
        );
        for (final id in live()) {
          final view = game.project(playerId: id);
          expect(view['hostViewState'], isNull);
          if (id != hidden) {
            expect(jsonEncode(view), isNot(contains(word as String)));
          }
          expect(view['result'], isNull);
        }
        expect(game.project(host: true)['privateState'], isNull);
        expect(
          jsonEncode(game.project(host: true)),
          isNot(contains(word as String)),
        );
        final private = own('p0');
        start(n, mode: mode, seed: n);
        expect(own('p0'), private);
        describeAll();
        remove(hidden);
        expect(result()['winner'], 'civilian');
        expect(result()['spyId'], hidden);
        expect(result()['spyWord'], word);
      }
    }
    expect(assignments.length, greaterThan(1));
    for (final key in Undercover.themes.keys) {
      start(3, options: {'theme': key});
      expect(own('p1')!['word'], isNotEmpty);
    }
  });
  test('turn order, Unicode code points, exact payload, and deadline skip', () {
    start(3);
    expect(pub()['speakerId'], 'p0');
    expect(game.deadline, 45100);
    final before = game.project();
    expect(
      () => play('p1', 'describe', {'text': '过早'}),
      denied('NOT_YOUR_TURN'),
    );
    for (final value in [1, ' ', '\u0000', '\u202e', '啊' * 81, '🍇' * 81]) {
      expect(
        () => play('p0', 'describe', {'text': value}),
        denied('INVALID_ACTION'),
      );
    }
    expect(
      () => play('p0', 'describe', {'text': '测试', 'extra': 1}),
      denied('INVALID_ACTION'),
    );
    expect(() => vote('p0', 'p1'), denied('INVALID_ACTION'));
    expect(game.project(), before);
    play('p0', 'describe', {'text': '🍇' * 80});
    expect(pub()['speakerId'], 'p1');
    now = game.deadline!;
    expect(game.expire(now), isTrue);
    expect((pub()['clues'] as Map).containsKey('p1'), isTrue);
    expect((pub()['clues'] as Map)['p1'], isNull);
    play('p2', 'describe', {'text': '<i>线索</i>'});
    expect(game.deadline, now + 30000);
    expect(game.project()['phase'], 'vote');
    expect(
      () => play('p1', 'describe', {'text': '重复'}),
      denied('INVALID_ACTION'),
    );
  });
  test(
    'secret ballots cannot be revised or cast on self, a second tie draws',
    () {
      start(4);
      describeAll();
      final phase = game.phaseId, deadline = game.deadline;
      expect(() => vote('p0', 'p0'), denied('INVALID_ACTION'));
      expect(() => vote('p0', 'gone'), denied('INVALID_ACTION'));
      expect(
        () => play('p0', 'abstain', {'value': 2}),
        denied('INVALID_ACTION'),
      );
      vote('p0', 'p1');
      expect(game.deadline, deadline);
      expect(game.phaseId, phase);
      final first = game.project(host: true)..remove('deadline');
      expect(() => play('p0', 'abstain'), denied('INVALID_ACTION'));
      expect(pub()['submitted'], 1);
      expect(own('p0')!['actions'], isEmpty);
      start(4);
      describeAll();
      vote('p0', 'p2');
      expect(game.project(host: true)..remove('deadline'), first);
      start(4);
      describeAll();
      tie();
      expect(game.project()['phase'], 'runoff');
      expect(pub()['candidateIds'], ['p0', 'p1']);
      expect(pub()['submitted'], 0);
      expect(() => vote('p0', 'p2'), denied('INVALID_ACTION'));
      tie();
      expect(result()['winner'], 'draw');
      expect(result()['reason'], 'tie');
      expect(result()['tallies'], hasLength(2));
      expect(own('p2'), isNull);
    },
  );
  test(
    'vote timeout abstains, partial votes resolve and a runoff can eliminate',
    () {
      start(3);
      describeAll();
      final target = live().firstWhere((p) => p != spy());
      vote(live().firstWhere((p) => p != target), target);
      expect(game.expire(game.deadline!), isTrue);
      expect(result()['winner'], 'spy');
      expect((result()['tallies'] as List).single['abstained'], 2);
      start(4);
      describeAll();
      tie();
      remove('p0');
      expect((pub()['tallies'] as List).last['eliminatedId'], 'p0');
      for (final redo in [false, true]) {
        start(4);
        describeAll();
        if (redo) tie();
        game.expire(game.deadline!);
        expect(result()['winner'], 'draw');
        expect(result()['reason'], 'abstained');
      }
    },
  );
  test(
    'eliminated players only observe, next round votes and clues start empty',
    () {
      start(5);
      final hidden = spy();
      describeAll();
      final out = live().firstWhere((id) => id != hidden);
      remove(out);
      expect(own(out), isNull);
      expect(pub()['round'], 2);
      expect(pub()['clues'], isEmpty);
      expect(
        () => play(out, 'describe', {'text': '退出'}),
        denied('INVALID_ACTION'),
      );
      describeAll();
      expect(() => vote(out, hidden), denied('INVALID_ACTION'));
      expect(() => vote(hidden, out), denied('INVALID_ACTION'));
      remove(hidden);
      expect(result()['winner'], 'civilian');
      expect(result()['tallies'], hasLength(2));
    },
  );
  test('departures preserve other turns, invalidate unfinished votes, and decide victory', () {
    start(6);
    final normal = live().where((id) => id != spy()).toList();
    final due = game.deadline;
    game.depart({normal.last}, now + 1);
    expect(game.deadline, due);
    describeAll();
    play(normal[0], 'abstain');
    game.depart({normal[1]}, now + 1);
    expect(pub()['submitted'], 0);
    expect(pub()['round'], 2);
    expect(pub()['tallies'], isEmpty);
    game.depart({spy()}, now + 2);
    expect(result()['winner'], 'civilian');
    start(3);
    game.depart({live().firstWhere((id) => id != spy())}, now);
    expect(result()['winner'], 'spy');
    start(5);
    game.pause(now);
    game.depart(live().toSet(), now);
    game.resume(now + 1);
    expect(result(), {'winner': 'aborted', 'reason': 'empty'});
  });
  test(
    'departing speakers advance the clock and the last one starts the vote',
    () {
      start(6);
      final ordinary = live().where((id) => id != spy()).toList();
      final first = ordinary.first;
      if (first != 'p0') play('p0', 'describe', {'text': '开场'});
      expect(pub()['speakerId'], first);
      game.depart({first}, ++now);
      expect(game.deadline, now + 45000);
      expect(pub()['speakerId'], isNot(first));
      final last = ordinary.last;
      while (pub()['speakerId'] != last) {
        play(pub()['speakerId'] as String, 'describe', {'text': '我的线索'});
      }
      if (last != live().last) {
        game.depart({last}, ++now);
        expect(pub()['speakerId'], spy());
        play(spy(), 'describe', {'text': '收尾'});
      } else {
        game.depart({last}, ++now);
      }
      expect(game.project()['phase'], 'vote');
      expect(game.deadline, now + 30000);
      expect(pub()['candidateIds'], live());
      now = game.deadline!;
      expect(
        () => game.play(spy(), game.phaseId, const Play('abstain', {}), now),
        denied('INVALID_PHASE'),
      );
      expect(game.expire(now), isTrue);
      expect(result()['reason'], 'abstained');
    },
  );
  test('ten seats progress to parity, eliminated observers can leave during voting', () {
    for (final mode in HostMode.values) {
      start(10, mode: mode);
      final hidden = spy();
      final normal = live().where((p) => p != hidden).toList();
      for (var i = 0; i < 8; i++) {
        expect(pub()['round'], i + 1);
        describeAll();
        if (i > 0) {
          final phase = game.phaseId;
          final due = game.deadline;
          game.depart({normal[i - 1]}, ++now);
          expect(game.phaseId, phase);
          expect(game.deadline, due);
        }
        remove(normal[i]);
      }
      expect(result()['winner'], 'spy');
      expect(result()['tallies'], hasLength(8));
    }
  });
  test('host abort never reveals the deal, paused or playing', () {
    for (final pause in [false, true]) {
      start(5);
      final secret = own('p0')!['word'] as String;
      if (pause) game.pause(now);
      game.finish(now + 10);
      expect(result(), {'winner': 'aborted', 'reason': 'host'});
      expect(
        jsonEncode(game.project(playerId: 'p0', host: true)),
        isNot(contains(secret)),
      );
    }
  });
}
