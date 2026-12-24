import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:host_app/domain/room_coordinator.dart';

import '../../../test/support/secrets.dart';

Matcher rejects(String code) =>
    throwsA(isA<RoomError>().having((e) => e.code, 'code', code));

class Probe extends Secrets {
  Probe({this.failSetup = false});
  final bool failSetup;
  bool rejectDeparture = false;
  late GameSetup setup;
  final events = <GameEvent>[];
  final contexts = <ActionContext>[];
  @override
  int createInitialState(GameSetup setup) {
    if (failSetup) throw StateError('private diagnostic');
    this.setup = setup;
    return 0;
  }

  @override
  GameStep<int> handleAction(
    int state,
    ActionContext context,
    GameEvent event,
  ) {
    if (rejectDeparture && event is Departures) {
      throw const GameError('INVALID_STATE');
    }
    if (event is Play && event.type != 'advance' && event.type != 'stay') {
      throw const GameError('INVALID_ACTION');
    }
    contexts.add(context);
    events.add(event);
    return GameStep(
      event is EndMatch ? 3 : state + 1,
      nextPhase:
          event is! Departures && !(event is Play && event.type == 'stay'),
    );
  }

  @override
  bool isFinished(int state) => state == 3;
}

void main() {
  late RoomCoordinator room;
  late Probe rules;
  late PlayerSession a, b;
  var now = 1000;
  PlayerSession join(String id) {
    final token = room.join('000042', room.id, id, id, 'leaf')['sessionToken'];
    final session = room.session(token);
    room.connect(session);
    room.ready(session, 'r', true);
    return session;
  }

  void create({
    HostMode mode = HostMode.spectator,
    Probe? plugin,
    void Function()? notify,
  }) {
    rules = plugin ?? Probe();
    now = 1000;
    room = RoomCoordinator(
      mode: mode,
      capacity: 4,
      invitation: secureId(),
      pin: '000042',
      game: GameRegistry().register(rules),
      clock: () => now,
      gameRandom: Random(2),
    );
    addTearDown(room.close);
    room.open(onTimedChange: notify);
    if (mode == HostMode.player) room.hostReady(true);
    a = join('a');
    b = join('b');
  }

  Json play([String type = 'advance']) => {
    'matchId': room.snapshot()['matchId'],
    'phaseId': room.snapshot()['phaseId'],
    'actionType': type,
    'params': <String, dynamic>{},
  };

  test('reject invalid options before preparing, and recover from a failed initialization', () {
    create();
    final before = room.version;
    expect(
      () => room.startGame(options: {'bad': 1}),
      rejects('INVALID_ACTION'),
    );
    expect(room.version, before);
    expect(room.status, RoomStatus.waiting);
    room.close();
    create(plugin: Probe(failSetup: true));
    expect(room.startGame, rejects('INTERNAL_ERROR'));
    expect(room.status, RoomStatus.waiting);
    expect(room.snapshot()['matchId'], isNull);
    room.changeMode(HostMode.player);
  });

  test('frozen seats, one commit per move, dedup across phases and stale rematch actions', () {
    create();
    room.startGame();
    final before = room.version;
    expect(rules.setup.players.map((p) => p.id), [a.playerId, b.playerId]);
    expect(() => rules.setup.players.clear(), throwsUnsupportedError);
    expect(room.snapshot()['gameId'], 'secrets');
    expect(() => room.lock(true), rejects('INVALID_STATE'));
    expect(() => room.changeMode(HostMode.player), rejects('INVALID_STATE'));
    expect(() => join('c'), rejects('INVALID_STATE'));
    expect(
      () => room.hostPlay('m', 'p', const Play('advance', {})),
      rejects('NOT_AUTHORIZED'),
    );
    final old = play()
      ..['params'] = {
        'value': 1,
        'list': [true, false],
      };
    final invalid = play('timeout');
    expect(
      () => room.gameAction(a, 'denied', invalid),
      rejects('INVALID_ACTION'),
    );
    expect(
      () => room.gameAction(a, 'denied', old),
      rejects('REQUEST_ID_CONFLICT'),
    );
    expect(() => room.gameAction(a, 'r', old), rejects('REQUEST_ID_CONFLICT'));
    expect(room.version, before);
    final v = room.gameAction(a, 'move', old);
    expect(v, before + 1);
    expect(rules.contexts.single.playerId, a.playerId);
    expect(rules.contexts.single.phaseId, old['phaseId']);
    expect(rules.contexts.single.now, 1000);
    expect(rules.contexts.single.random, same(rules.setup.random));
    expect(() => room.gameAction(a, 'late', old), rejects('INVALID_PHASE'));
    expect(
      () => room.gameAction(a, 'denied', invalid),
      rejects('INVALID_ACTION'),
    );
    expect(room.version, v);
    room.finish();
    expect(room.status, RoomStatus.finished);
    expect(room.finish, rejects('INVALID_STATE'));
    expect(rules.results, 1);
    room.returnToLobby();
    expect(room.canStart, isFalse);
    room.ready(a, 'a2', true);
    room.ready(b, 'b2', true);
    room.startGame();
    final rematchVersion = room.version;
    expect(room.snapshot()['matchId'], isNot(old['matchId']));
    expect(() => room.gameAction(a, 'old', old), rejects('STALE_MATCH'));
    expect(
      room.gameAction(a, 'move', {
        ...old,
        'params': {
          'list': [true, false],
          'value': 1,
        },
      }),
      v,
    );
    expect(room.version, rematchVersion);
    expect(room.snapshot()['publicState'], {'step': 0});
  });

  test(
    'only the participating host gets a player projection and player action',
    () {
      create(mode: HostMode.player);
      room.startGame();
      final host = room.hostSnapshot();
      expect(host['privateState'], {'secret': 'only-${room.hostPlayerId}'});
      expect(host['hostViewState'], {'count': 0});
      expect(room.snapshot(a)['hostViewState'], isNull);
      room.hostPlay(host['matchId'], host['phaseId'], const Play('stay', {}));
      expect(rules.contexts.single.playerId, room.hostPlayerId);
      expect(room.snapshot()['phaseId'], host['phaseId']);
      expect(room.snapshot()['deadline'], 6000);
      room.pause();
      room.finish();
      expect(room.hostSnapshot()['privateState'], isNull);
      expect(rules.events.last, isA<EndMatch>());
    },
  );

  test('deadline equality beats a player, delayed wake catches up without adding time', () {
    create();
    room.startGame();
    final old = play();
    final v = room.version;
    now = 6000;
    expect(() => room.gameAction(a, 'late', old), rejects('INVALID_PHASE'));
    expect(rules.events.single, isA<PhaseTimeout>());
    expect(room.version, v + 1);
    now = 20000;
    room.expire();
    expect(room.version, v + 3);
    expect(rules.contexts.map((c) => c.now), [6000, 11000, 16000]);
    expect(room.status, RoomStatus.finished);
    expect(room.snapshot()['deadline'], isNull);
    expect(rules.results, 1);
  });

  test('pause retains time while offline seats survive two hours and leave is irreversible', () {
    create();
    room.startGame();
    final before = play();
    now = 2300;
    room.pause();
    room.disconnect(a);
    now += const Duration(hours: 2).inMilliseconds;
    room.expire();
    room.connect(a);
    expect(room.snapshot(a)['remainingMs'], 3700);
    expect(room.snapshot(a)['privateState'], isNotNull);
    expect(
      () => room.gameAction(a, 'paused', before),
      rejects('INVALID_STATE'),
    );
    room.leave(b);
    expect(() => room.snapshot(b), rejects('SESSION_EXPIRED'));
    expect(room.players, hasLength(2));
    expect(rules.events, isEmpty);
    room.resume();
    expect((rules.events.single as Departures).ids, {b.playerId});
    expect(room.snapshot()['deadline'], now + 3700);
    expect(() => room.gameAction(a, 'stale', before), rejects('INVALID_PHASE'));
    room.finish();
    room.returnToLobby();
    expect(room.players.single.playerId, a.playerId);
    expect(room.players.single.isReady, isFalse);
  });

  test('disconnect alone does not leave, simultaneous expiry is one internal event on resume', () {
    create();
    room.startGame();
    room.pause();
    room.disconnect(a);
    room.disconnect(b);
    now += const Duration(minutes: 125).inMilliseconds;
    room.expire();
    expect(rules.events, isEmpty);
    expect(() => room.connect(a), rejects('SESSION_EXPIRED'));
    room.resume();
    expect((rules.events.single as Departures).ids, {a.playerId, b.playerId});
    expect(rules.contexts.single.playerId, isNull);
  });

  testWidgets(
    'real coordinator timer publishes once, pause and close cancel stale callbacks',
    (tester) async {
      int pushes = 0;
      create(notify: () => pushes++);
      room.startGame();
      now = 2000;
      room.pause();
      now = 6000;
      await tester.pump(const Duration(seconds: 5));
      expect(pushes, 0);
      room.resume();
      now = 10000;
      await tester.pump(const Duration(seconds: 4));
      expect(pushes, 1);
      expect(rules.events.single, isA<PhaseTimeout>());
      room.close();
      now = 20000;
      await tester.pump(const Duration(seconds: 10));
      expect(pushes, 1);
    },
  );

  test('rejected actions keep their original decision after a pause, without advancing the room', () {
    create();
    room.startGame();
    room.pause();
    final version = room.version;
    final late = play();
    expect(() => room.gameAction(a, 'blocked', late), rejects('INVALID_STATE'));
    expect(room.version, version);
    room.resume();
    expect(() => room.gameAction(a, 'blocked', late), rejects('INVALID_STATE'));
    expect(room.version, version + 1);
    expect(rules.events, isEmpty);
  });

  test(
    'a rejected resume keeps the phase, remaining time and pending departures',
    () {
      create();
      room.startGame();
      room.pause();
      room.leave(b);
      final snapshot = room.snapshot(a);
      final version = room.version;
      rules.rejectDeparture = true;
      expect(room.resume, rejects('INVALID_STATE'));
      expect(room.snapshot(a), snapshot);
      expect(room.version, version);
      expect(
        () => room.gameAction(a, 'denied', play()),
        rejects('INVALID_STATE'),
      );
      rules.rejectDeparture = false;
      room.resume();
      expect((rules.events.single as Departures).ids, {b.playerId});
      expect(room.status, RoomStatus.playing);
    },
  );
}
