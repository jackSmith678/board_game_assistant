import 'dart:convert';
import 'dart:io';

import 'package:game_protocol/game_protocol.dart';
import 'package:test/test.dart';

void main() {
  final samples = jsonDecode(
    File('test/fixtures/realtime.json').readAsStringSync(),
  ) as Json;
  test('shared browser commands decode without trusting a client identity', () {
    final client = samples['client'] as Json;
    expect(client, hasLength(6));
    for (final e in client.entries) {
      final msg = {
        'type': e.key,
        'payload': e.value,
        'requestId': 'a',
        'roomId': 'r',
        'timestamp': 3,
        'protocolVersion': 1,
      };
      final decoded = ClientMessage.parse(jsonDecode(jsonEncode(msg)) as Json);
      expect(decoded.type, e.key);
      expect(decoded.payload, e.value);
      expect(
        () => ClientMessage.parse({...msg, 'playerId': 'other'}),
        throwsA(isA<RoomError>()),
      );
      expect(
        () => ClientMessage.parse({...msg, 'payload': null}),
        throwsA(isA<RoomError>()),
      );
    }
  });
  test('all shared server messages serialize with a consistent envelope', () {
    final server = samples['server'] as Json;
    expect(server, hasLength(12));
    for (final e in server.entries) {
      final msg = serverMessage(
        e.key,
        e.value,
        roomId: 'r',
        version: 2,
        id: 'sample',
      );
      final result = jsonDecode(jsonEncode(msg));
      expect(result.remove('timestamp'), isA<int>());
      expect(result, {
        'type': e.key,
        'payload': e.value,
        'requestId': 'sample',
        'roomId': 'r',
        'stateVersion': 2,
        'protocolVersion': 1,
      });
    }
  });
  test('reject contradictory timing, unsafe version and malformed action', () {
    expect(
      const RealtimeConfig(heartbeatMs: 500, timeoutMs: 400).validate,
      throwsArgumentError,
    );
    expect(isVersion(9007199254740992), isFalse);
    final msg = {
      'type': 'game.action',
      'payload': {
        'matchId': 'm',
        'phaseId': 'p',
        'actionType': 'play',
        'params': [],
      },
      'requestId': 'a',
      'roomId': 'r',
      'timestamp': 3,
      'protocolVersion': 1,
    };
    expect(() => ClientMessage.parse(msg), throwsA(isA<RoomError>()));
    expect(
      () => ClientMessage.parse({...msg, 'protocolVersion': 1.0}),
      throwsA(isA<RoomError>()),
    );
  });
}
