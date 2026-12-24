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
  test('initially absent and disconnected sessions expire without extending on validation', () {
    room.open();
    final first = join('a');
    final a = room.session(first['sessionToken']);
    room.connect(a);
    room.disconnect(a);
    join('b');
    now += 119999;
    room.session(first['sessionToken']);
    now++;
    room.expire();
    expect(room.players, isEmpty);
    expect(() => room.session(first['sessionToken']), fails('SESSION_EXPIRED'));
  });
}
