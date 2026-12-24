import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:host_app/domain/room_coordinator.dart';

Matcher fails(String code) =>
    throwsA(isA<RoomError>().having((e) => e.code, 'code', code));

void main() {
  late RoomCoordinator room;
  late String invitation;
  var now = 1000;
  setUp(() {
    now = 1000;
    invitation = secureId();
    room = RoomCoordinator(
      mode: HostMode.spectator,
      capacity: 2,
      invitation: invitation,
      pin: '000041',
      clock: () => now,
    );
  });
  Json join(String id, [String? nickname]) =>
      room.join(invitation, room.id, id, nickname ?? id, 'leaf');
  test('creating only enters waiting after successful start and closes permanently', () {
    expect(room.status, RoomStatus.creating);
    expect(() => join('a'), fails('INVALID_STATE'));
    room.open();
    expect(room.version, 1);
    final a = join('a');
    room.close();
    room.close();
    expect(room.status, RoomStatus.closed);
    expect(() => room.session(a['sessionToken']), fails('ROOM_CLOSED'));
    expect(() => room.open(), fails('ROOM_CLOSED'));
  });
  test('normalizes, rejects unsafe names and invalid avatars, reserves last free seat', () {
    room.open();
    for (final bad in [' ', 'a\u0000b', 'x' * 17, '\u202e123', '\nabc']) {
      expect(() => join('x', bad), fails('INVALID_REQUEST'));
    }
    expect(
      () => room.join(invitation, room.id, 'x', 'A', 'unknown'),
      fails('INVALID_REQUEST'),
    );
    join('1', ' e\u0301 ');
    expect(room.players.single.nickname, 'é');
    expect(() => join('2', 'é'), fails('NICKNAME_TAKEN'));
    expect(() => join('1', 'new'), fails('DUPLICATE_REQUEST'));
    join('2');
    expect(() => join('3'), fails('ROOM_FULL'));
    final v = room.version;
    expect(() => room.changeMode(HostMode.player), fails('ROOM_FULL'));
    expect(room.version, v);
    expect(room.mode, HostMode.spectator);
  });
  test('host has a seat only as player, switching resets ready and preparing freezes the list', () {
    room.open();
    final a = room.session(join('a')['sessionToken']);
    room.connect(a);
    room.ready(a, 'r', true);
    room.changeMode(HostMode.player);
    expect(room.players.length, 2);
    expect(room.players.every((p) => !p.isReady), isTrue);
    expect(() => room.prepare(), fails('INVALID_STATE'));
    room.hostReady(true);
    room.ready(a, 's', true);
    room.prepare();
    expect(() => room.changeMode(HostMode.spectator), fails('INVALID_STATE'));
    expect(() => join('b'), fails('INVALID_STATE'));
    expect(() => room.kick(a.playerId), fails('INVALID_STATE'));
    expect(() => room.ready(a, 't', false), fails('INVALID_STATE'));
  });
  test('lock rejects new joins, preserves session, secret-free snapshot and idempotent writes', () {
    room.open();
    final first = join('a');
    final secret = first['sessionToken'] as String;
    final a = room.session(secret);
    room.connect(a);
    room.lock(true);
    expect(() => join('b'), fails('ROOM_LOCKED'));
    expect(room.session(secret), same(a));
    expect(() => room.session(invitation), fails('SESSION_EXPIRED'));
    expect(() => room.authorizeJoin(room.code), fails('INVALID_JOIN_TOKEN'));
    final result = room.ready(a, 'r', true);
    final version = room.version;
    expect(room.ready(a, 'r', true), result);
    expect(() => room.ready(a, 'r', false), fails('REQUEST_ID_CONFLICT'));
    expect(room.version, version);
    final json = jsonEncode(room.snapshot());
    for (final hidden in [
      secret,
      invitation,
      'sessionToken',
      'joinToken',
      'hostId',
    ]) {
      expect(json, isNot(contains(hidden)));
    }
    room.kick(a.playerId);
    expect(() => room.session(secret), fails('SESSION_EXPIRED'));
    expect(() => room.ready(a, 'r', true), fails('SESSION_EXPIRED'));
  });
  test('only seats with a previous handshake get the long recovery window', () {
    room.open();
    final first = join('a'), absent = join('b');
    final secret = first['sessionToken'] as String;
    final session = room.session(secret);
    room.connect(session);
    room.ready(session, 'prepare', true);
    room.lock(true);
    room.disconnect(session);
    now += const Duration(minutes: 2).inMilliseconds - 1;
    room.session(absent['sessionToken']);
    now++;
    room.expire();
    expect(
      () => room.session(absent['sessionToken']),
      fails('SESSION_EXPIRED'),
    );
    expect(room.players.single.playerId, session.playerId);
    now += const Duration(minutes: 118).inMilliseconds;
    room.expire();
    room.connect(room.session(secret));
    expect(room.players.single.playerId, session.playerId);
    expect(room.players.single.isReady, isTrue);
    expect(room.players.single.connected, isTrue);
    expect(room.locked, isTrue);
    now += const Duration(hours: 3).inMilliseconds;
    room.expire();
    expect(room.session(secret), same(session));
  });
  test(
    'each disconnect gets a new window, validation alone does not renew it',
    () {
      room.open();
      final secret = join('a')['sessionToken'] as String;
      final session = room.session(secret);
      room.connect(session);
      for (var i = 0; i < 2; i++) {
        room.disconnect(session);
        now += const Duration(hours: 2, minutes: 5).inMilliseconds - 1;
        expect(room.session(secret), same(session));
        if (i == 0) room.connect(session);
      }
      now++;
      expect(() => room.session(secret), fails('SESSION_EXPIRED'));
      room.expire();
      expect(room.players, isEmpty);
    },
  );

  test('the standard lobby stays usable with every seat ready and no registered game', () {
    room.open();
    for (final name in ['a', 'b']) {
      final s = room.session(join(name)['sessionToken']);
      room.connect(s);
      room.ready(s, 'ready', true);
    }
    expect(room.canStart, isFalse);
    final before = room.version;
    expect(room.startGame, fails('INVALID_STATE'));
    expect(room.version, before);
    expect(room.snapshot()['matchId'], isNull);
    expect(room.status, RoomStatus.waiting);
  });
}
