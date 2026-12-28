import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:host_app/domain/room_coordinator.dart';
import 'package:host_app/infrastructure/asset_web_host.dart';
import 'package:host_app/infrastructure/lobby_server.dart';

import '../../../test/legacy/game_plugins.dart';

void main() {
  test('two hours offline restores the same deal or the latest result', () {
    for (final pause in [true, false]) {
      var now = 0;
      final room = RoomCoordinator(
        mode: HostMode.spectator,
        capacity: 3,
        invitation: secureId(),
        pin: '000042',
        game: GameRegistry().register(const Undercover()),
        clock: () => now,
      )..open();
      addTearDown(room.close);
      final tokens = <String>[];
      for (var i = 0; i < 3; i++) {
        final seat = room.join('000042', room.id, 'join$i', '桌友$i', 'leaf');
        tokens.add(seat['sessionToken'] as String);
        final session = room.session(tokens.last);
        room.connect(session);
        room.ready(session, 'ready$i', true);
      }
      room.startGame();
      final first = room.session(tokens.first);
      final original = room.snapshot(first);
      now += 5000;
      if (pause) room.pause();
      room.disconnect(first);
      now += const Duration(hours: 2).inMilliseconds;
      room.expire();
      final restored = room.session(tokens.first);
      room.connect(restored);
      expect(restored.playerId, first.playerId);
      expect(room.snapshot(restored)['matchId'], original['matchId']);
      if (pause) {
        expect(room.snapshot(restored)['remainingMs'], 40000);
        room.resume();
        expect(room.snapshot(restored)['deadline'], now + 40000);
        expect(
          room.snapshot(restored)['privateState'],
          original['privateState'],
        );
      } else {
        expect(room.status, RoomStatus.finished);
        expect(room.snapshot(restored)['privateState'], isNull);
        expect(room.snapshot(restored)['result']['reason'], 'abstained');
      }
    }
  });

  for (final mode in HostMode.values) {
    test(
      '${mode.name} host runs 10 seats through a test plugin and WebSocket',
      () async {
        const pin = '000042';
        final room = RoomCoordinator(
          mode: mode,
          capacity: 10,
          invitation: secureId(),
          pin: pin,
          game: GameRegistry().register(const Undercover()),
        );
        final server = LobbyServer(
          room,
          AssetWebHost({
            'index.html': utf8.encode('<script src="/local.js"></script>'),
            'local.js': [1],
          }),
          onChanged: () {},
        );
        final sockets = <String, WebSocket>{};
        final inbox = <String, StreamIterator<dynamic>>{};
        final tokens = <String, String>{};
        addTearDown(() async {
          await server.stop();
          for (final socket in sockets.values) {
            await socket.close();
          }
        });
        await server.start(['127.0.0.1'], preferred: 0);
        expect(room.gameId, 'undercover_original');
        final origin = 'http://127.0.0.1:${server.port}';
        var seq = 0;
        void send(String id, String type, Json payload) {
          sockets[id]!.add(
            jsonEncode({
              'protocolVersion': 1,
              'type': type,
              'requestId': 'r${++seq}',
              'timestamp': 0,
              'roomId': room.id,
              'payload': payload,
            }),
          );
        }

        Future<Json> read(String id, String type, {int? version}) async {
          final stream = inbox[id]!;
          while (await stream.moveNext().timeout(const Duration(seconds: 4))) {
            final msg = jsonDecode(stream.current as String) as Json;
            if (msg['type'] == type &&
                (version == null || msg['stateVersion'] == version)) {
              return msg['payload'] as Json;
            }
            if (msg['type'] == 'session.error') {
              fail(msg['payload']['errorCode'] as String);
            }
          }
          fail('Missing frame: $type');
        }

        Future<void> connect(String id) async {
          final ws = await WebSocket.connect(
            'ws://127.0.0.1:${server.port}/ws',
            headers: {'Origin': origin},
          );
          sockets[id] = ws;
          inbox[id] = StreamIterator(ws);
          send(id, 'session.hello', {'sessionToken': tokens[id]});
          await read(id, 'session.accepted');
        }

        if (mode == HostMode.player) server.hostReady(true);
        while (room.players.length < 10) {
          final n = room.players.length;
          final data = room.join(pin, room.id, 'join$n', '玩家$n', 'star');
          final id = data['playerId'] as String;
          tokens[id] = data['sessionToken'];
          await connect(id);
          send(id, 'player.ready', {'isReady': true});
          await read(id, 'room.action_result');
        }
        expect(room.canStart, isTrue);
        server.startGame(options: {'theme': 'daily'});
        final deal = room.hostSnapshot();
        final ids = room.players.map((p) => p.playerId).toList();
        final cards = <String, Json>{};
        for (final id in ids) {
          final view = id == room.hostPlayerId
              ? deal
              : await read(id, 'room.snapshot', version: room.version);
          if (id != room.hostPlayerId) expect(view['hostViewState'], isNull);
          cards[id] = view['privateState'] as Json;
        }
        if (mode == HostMode.spectator) expect(deal['privateState'], isNull);
        final spy = ids.singleWhere((id) => cards[id]!['role'] == 'spy');
        final spyWord = cards[spy]!['word'] as String;
        expect(jsonEncode(room.snapshot()), isNot(contains(spyWord)));
        for (final id in ids.where((id) => id != spy)) {
          expect(cards[id]!['word'], isNot(spyWord));
        }
        final replacement = tokens.keys.first;
        await connect(replacement);
        final restored = await read(
          replacement,
          'room.snapshot',
          version: room.version,
        );
        expect(restored['privateState'], cards[replacement]);
        expect(restored['publicState'], deal['publicState']);
        Future<void> action(
          String id,
          String type,
          Json params, {
          bool reject = false,
        }) async {
          final state = room.snapshot();
          final version = room.version;
          if (id == room.hostPlayerId) {
            server.hostPlay(
              state['matchId'],
              state['phaseId'],
              Play(type, params),
            );
          } else {
            send(id, 'game.action', {
              'matchId': state['matchId'],
              'phaseId': state['phaseId'],
              'actionType': type,
              'params': params,
            });
            if (reject) {
              expect(
                (await read(id, 'session.error'))['errorCode'],
                'INVALID_ACTION',
              );
              expect(room.version, version);
              return;
            }
            await read(id, 'game.action_result');
          }
          expect(room.version, version + 1);
        }

        for (final id in ids) {
          await action(id, 'describe', {'text': '普通线索'});
        }
        expect(room.snapshot()['phase'], 'vote');
        for (final id in ids) {
          if (id == spy) {
            await action(id, 'abstain', {});
          } else {
            await action(id, 'vote', {'targetPlayerId': spy});
          }
          if (id == replacement) await action(id, 'abstain', {}, reject: true);
        }
        expect(room.status, RoomStatus.finished);
        for (final id in tokens.keys) {
          final end = await read(id, 'room.snapshot', version: room.version);
          expect(end['privateState'], isNull);
          expect(end['result']['winner'], 'civilian');
          expect(end['result']['spyId'], spy);
        }
        server.returnToLobby();
        expect(room.status, RoomStatus.waiting);
        expect(room.players.every((p) => !p.isReady), isTrue);
      },
    );
  }
}
