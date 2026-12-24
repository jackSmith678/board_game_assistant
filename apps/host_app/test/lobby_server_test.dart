import 'dart:io';
import 'dart:async';
import 'dart:convert';

import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:host_app/domain/room_coordinator.dart';
import 'package:host_app/infrastructure/asset_web_host.dart';
import 'package:host_app/infrastructure/lobby_server.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/secrets.dart';

void main() {
  late String token, base, roomId;
  late HttpClient client;
  late LobbyServer server;
  final sockets = <WebSocket>[];
  Future<void> startServer(
    RealtimeConfig config, {
    int Function()? clock,
    GamePlugin<Object>? plugin,
  }) async {
    token = secureId();
    final room = RoomCoordinator(
      mode: HostMode.spectator,
      capacity: 2,
      invitation: token,
      pin: '000042',
      config: config,
      clock: clock,
      game: plugin == null ? null : GameRegistry().register(plugin),
    );
    roomId = room.id;
    final assets = AssetWebHost({
      'index.html': utf8.encode('<script src="/app.js"></script>'),
      'app.js': utf8.encode('local()'),
    });
    server = LobbyServer(room, assets, onChanged: () {});
    await server.start(['192.168.1.2'], preferred: 0);
    base = 'http://127.0.0.1:${server.port}';
    client = HttpClient()..findProxy = (_) => 'DIRECT';
  }

  setUp(() async {
    await startServer(
      const RealtimeConfig(
        handshakeMs: 500,
        heartbeatMs: 100,
        timeoutMs: 800,
        reconnectWindowMs: 3000,
      ),
    );
  });
  tearDown(() async {
    await server.stop();
    for (final ws in sockets) {
      await ws.close();
    }
    sockets.clear();
    client.close(force: true);
  });
  Future<Json> api(
    String path, {
    String? key,
    Json? body,
    Object status = 200,
  }) async {
    final r = await client.openUrl(
      body == null ? 'GET' : 'POST',
      Uri.parse('$base/api/$path'),
    );
    if (key != null) r.headers.set('authorization', 'Bearer $key');
    if (body != null) {
      r.headers.set('origin', base);
      r.headers.contentType = ContentType.json;
      r.write(
        jsonEncode({
          'protocolVersion': 1,
          'requestId': 'j1',
          'roomId': roomId,
          ...body,
        }),
      );
    }
    final response = await r.close();
    final json = jsonDecode(await utf8.decodeStream(response)) as Json;
    expect(response.statusCode, status, reason: json['errorCode'] as String?);
    expect(response.headers.value('cache-control'), 'no-store');
    return json;
  }

  Future<Json> join(String name, {Object status = 201}) async {
    final result = await api(
      'join',
      key: token,
      body: {'nickname': name, 'avatarId': 'leaf', 'requestId': name},
      status: status,
    );
    return result['data'] ?? result;
  }

  Json msg(String type, Json payload, {String id = 'r1'}) => {
    'protocolVersion': 1,
    'roomId': roomId,
    'timestamp': 1,
    'requestId': id,
    'type': type,
    'payload': payload,
  };
  Future<WebSocket> open() async {
    final socket = await WebSocket.connect(
      '${base.replaceFirst('http', 'ws')}/ws',
      headers: {'Origin': base},
      customClient: client,
    );
    sockets.add(socket);
    return socket;
  }

  Future<Json> next(StreamIterator<dynamic> messages, String type) async {
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 4)),
      isTrue,
    );
    final m = jsonDecode(messages.current as String) as Json;
    expect(m['type'], type, reason: 'received ${m['type']}');
    expect(m['roomId'], roomId);
    expect(jsonEncode(m), isNot(contains(token)));
    return m;
  }

  Future<StreamIterator<dynamic>> hello(
    String secret, {
    String? failure,
  }) async {
    final ws = await open();
    final events = StreamIterator(ws);
    ws.add(jsonEncode(msg('session.hello', {'sessionToken': secret}, id: 'h')));
    if (failure != null) {
      expect(
        (await next(events, 'session.error'))['payload']['errorCode'],
        failure,
      );
    } else {
      await next(events, 'session.accepted');
      await next(events, 'room.snapshot');
    }
    return events;
  }

  test('only the authenticated peer receives its secret, including sync and replacement', () async {
    await server.stop();
    client.close(force: true);
    final rules = Secrets();
    await startServer(const RealtimeConfig(), plugin: rules);
    final a = await join('a'), b = await join('b');
    final sa = await hello(a['sessionToken']);
    final wa = sockets.last;
    final sb = await hello(b['sessionToken']);
    final wb = sockets.last;
    await next(sa, 'room.snapshot');
    for (final pair in [(wa, sa), (wb, sb)]) {
      pair.$1.add(jsonEncode(msg('player.ready', {'isReady': true})));
      await next(pair.$2, 'room.action_result');
      await next(sa, 'room.snapshot');
      await next(sb, 'room.snapshot');
    }
    server.startGame();
    final first = (await next(sa, 'room.snapshot'))['payload'] as Json;
    final other = (await next(sb, 'room.snapshot'))['payload'] as Json;
    expect(first['hostViewState'], isNull);
    expect(first['privateState'], {'secret': 'only-${a['playerId']}'});
    expect(other['privateState'], {'secret': 'only-${b['playerId']}'});
    expect(jsonEncode(other), isNot(contains('only-${a['playerId']}')));
    expect(server.room.hostSnapshot()['privateState'], isNull);
    expect(server.room.hostSnapshot()['hostViewState'], {'count': 0});
    expect(jsonEncode(await api('room', key: token)), isNot(contains('only-')));
    final replaced = await hello(a['sessionToken']);
    await next(sa, 'session.ended');
    final current = sockets.last;
    current.add(jsonEncode(msg('room.sync', {'lastStateVersion': 0})));
    expect((await next(replaced, 'room.snapshot'))['payload'], first);
    final play = msg('game.action', {
      'matchId': first['matchId'],
      'phaseId': first['phaseId'],
      'actionType': 'reveal',
      'params': {},
    }, id: 'play');
    final version = server.room.version;
    for (final claim in ['playerId', 'role', 'seatIndex', 'isHost']) {
      current.add(
        jsonEncode({
          ...play,
          'requestId': 'forged-$claim',
          'payload': {
            ...play['payload'],
            'params': {claim: b['playerId']},
          },
        }),
      );
      expect(
        (await next(replaced, 'session.error'))['payload']['errorCode'],
        'INVALID_REQUEST',
      );
      expect(server.room.version, version);
    }
    current.add(jsonEncode(play));
    final ack = await next(replaced, 'game.action_result');
    final end = await next(replaced, 'room.snapshot');
    expect(end['payload']['privateState'], isNull);
    expect(end['payload']['result'], {'settlement': 1});
    expect(end['stateVersion'], ack['stateVersion']);
    current.add(jsonEncode(play));
    expect(
      (await next(replaced, 'game.action_result'))['stateVersion'],
      ack['stateVersion'],
    );
    expect(rules.results, 1);
    server.returnToLobby();
    expect(
      (await next(replaced, 'room.snapshot'))['payload']['matchId'],
      isNull,
    );
    expect(server.room.players.every((p) => !p.isReady), isTrue);
  });

  test('concurrent requests for the final seat commit exactly once', () async {
    await join('a');
    final before = server.room.version;
    final replies = await Future.wait([
      join('b', status: anyOf(201, 409)),
      join('c', status: anyOf(201, 409)),
    ]);
    expect(replies.where((r) => r.containsKey('sessionToken')), hasLength(1));
    expect(
      replies.map((r) => r['errorCode']),
      unorderedEquals([null, 'ROOM_FULL']),
    );
    expect(server.room.players.map((p) => p.seatIndex), [0, 1]);
    expect(server.room.version, before + 1);
  });
  test(
    'summary accepts valid sessions and reports invalid invitations',
    () async {
      final a = await join('a');
      final summary = await api('room', key: a['sessionToken']);
      expect(summary['data']['roomId'], roomId);
      final bad = await api('room', key: secureId(), status: 401);
      expect(bad['errorCode'], 'INVALID_JOIN_TOKEN');
      expect(bad.containsKey('data'), isFalse);
    },
  );
  test(
    'summary, authenticated join, duplicate, capacity and explicit leave',
    () async {
      expect((await api('health'))['data']['status'], 'ok');
      expect((await api('room', key: token))['data']['roomId'], roomId);
      await api(
        'join',
        key: server.room.code,
        body: {'nickname': 'a', 'avatarId': 'leaf'},
        status: 401,
      );
      await api(
        'join',
        key: token,
        body: {'nickname': 'a', 'avatarId': 'leaf', 'protocolVersion': 2},
        status: 400,
      );
      await api(
        'join',
        key: token,
        body: {'nickname': 'a', 'avatarId': 'leaf', 'extra': 'x' * 17000},
        status: 413,
      );
      final a = await join('a');
      expect((await join('a', status: 409))['errorCode'], 'DUPLICATE_REQUEST');
      final second = await join('b');
      expect(second['playerId'], isNot(a['playerId']));
      expect((await join('c', status: 409))['errorCode'], 'ROOM_FULL');
      await api('leave', key: a['sessionToken'], body: {});
      await api(
        'reconnect',
        key: a['sessionToken'],
        body: {'lastStateVersion': 0},
        status: 401,
      );
      await hello(a['sessionToken'], failure: 'SESSION_EXPIRED');
    },
  );
  test('two clients receive same ready and cancel snapshots, reject spoof and revoke on kick and close', () async {
    final a = await join('a'), b = await join('b');
    final streamA = await hello(a['sessionToken']);
    final ws = sockets.last;
    final streamB = await hello(b['sessionToken']);
    await next(streamA, 'room.snapshot');
    ws.add(jsonEncode(msg('host.command', {})));
    expect(
      (await next(streamA, 'session.error'))['payload']['errorCode'],
      'NOT_AUTHORIZED',
    );
    ws.add(
      jsonEncode(
        msg('player.ready', {'playerId': b['playerId'], 'isReady': true}),
      ),
    );
    expect(
      (await next(streamA, 'session.error'))['payload']['errorCode'],
      'INVALID_REQUEST',
    );
    for (final value in [true, false]) {
      final action = msg('player.ready', {'isReady': value}, id: 'r$value');
      ws.add(jsonEncode(action));
      final ack = await next(streamA, 'room.action_result');
      final left = await next(streamA, 'room.snapshot');
      final right = await next(streamB, 'room.snapshot');
      expect(left['stateVersion'], ack['stateVersion']);
      expect(left['payload'], right['payload']);
      expect(left['payload']['players'][0]['isReady'], value);
      expect(left['payload']['players'][1]['isReady'], isFalse);
      expect(jsonEncode(left), isNot(contains('sessionToken')));
      ws.add(jsonEncode(action));
      expect(
        (await next(streamA, 'room.action_result'))['stateVersion'],
        ack['stateVersion'],
      );
    }
    server.kick(a['playerId']);
    expect(
      (await next(streamA, 'session.ended'))['payload']['reason'],
      'PLAYER_KICKED',
    );
    await next(streamB, 'room.snapshot');
    await hello(a['sessionToken'], failure: 'SESSION_EXPIRED');
    final closing = server.stop();
    await next(streamB, 'room.closed');
    await closing;
    expect(server.room.status, RoomStatus.closed);
    expect(
      () => server.room.session(b['sessionToken']),
      throwsA(isA<RoomError>()),
    );
  });
  test('locked lobby allows replacement, stale socket cannot mark replacement offline', () async {
    final a = await join('a');
    final old = await hello(a['sessionToken']);
    server.lock(true);
    await next(old, 'room.snapshot');
    expect((await join('b', status: 409))['errorCode'], 'ROOM_LOCKED');
    await api(
      'reconnect',
      key: a['sessionToken'],
      body: {'lastStateVersion': 0},
    );
    final current = await hello(a['sessionToken']);
    expect(
      (await next(old, 'session.ended'))['payload']['reason'],
      'SESSION_REPLACED',
    );
    sockets.last.add(jsonEncode(msg('player.ready', {'isReady': true})));
    await next(current, 'room.action_result');
    expect(
      (await next(
        current,
        'room.snapshot',
      ))['payload']['players'][0]['connectionStatus'],
      'connected',
    );
  });
  test('unauthenticated socket can never send ready', () async {
    final socket = await open();
    socket.add(jsonEncode(msg('player.ready', {'isReady': true})));
    await next(StreamIterator(socket), 'session.error');
  });
  test('replacing a connection keeps the session action limit', () async {
    final token = (await join('a'))['sessionToken'] as String;
    for (var round = 0; round < 2; round++) {
      final events = await hello(token);
      for (var i = 0; i < 6; i++) {
        sockets.last.add(
          jsonEncode(
            msg('player.ready', {'isReady': false}, id: 'r${round}_$i'),
          ),
        );
      }
      for (var i = 0; i < (round == 0 ? 6 : 4); i++) {
        await next(events, 'room.action_result');
      }
      if (round == 1) {
        final error = await next(events, 'session.error');
        expect(error['payload']['errorCode'], 'RATE_LIMITED');
      }
    }
  });
  test(
    'PIN works for summary and join but never for session recovery',
    () async {
      await api('room', key: server.room.code, status: 401);
      final summary = await api('room', key: '000042');
      expect(summary['data']['roomId'], roomId);
      final reply = await api(
        'join',
        key: '000042',
        body: {'nickname': 'pin', 'avatarId': 'leaf'},
        status: 201,
      );
      final session = reply['data']['sessionToken'];
      expect(session, hasLength(22));
      await api(
        'reconnect',
        key: '000042',
        body: {'lastStateVersion': 0},
        status: 401,
      );
      final config = await api('config', key: session);
      expect(config['data']['timeoutMs'], 800);
      expect(config['data']['reconnectWindowMs'], 3000);
    },
  );
  test(
    'wrong PIN budget spans summary and join, without blocking QR or sessions',
    () async {
      for (var i = 0; i < 5; i++) {
        await api('room', key: '000001', status: 401);
      }
      await api('room', key: '000042', status: 429);
      await api(
        'join',
        key: '000042',
        body: {'nickname': 'pin', 'avatarId': 'leaf'},
        status: 429,
      );
      final a = await join('a');
      await api('room', key: a['sessionToken']);
    },
  );
  test(
    'unbound connection times out and a silent peer is marked offline',
    () async {
      final idle = StreamIterator(await open());
      final error = await next(idle, 'session.error');
      expect(error['payload']['errorCode'], 'HANDSHAKE_TIMEOUT');
      final a = await join('a');
      final s = await hello(a['sessionToken']);
      expect(
        (await next(s, 'session.reconnect_required'))['payload']['reason'],
        'HEARTBEAT_TIMEOUT',
      );
      expect(server.room.players.single.connected, isFalse);
      await hello(a['sessionToken']);
      expect(server.room.players.single.connected, isTrue);
    },
  );
  test('heartbeat and sync keep version, duplicate after reconnect returns original commit', () async {
    final a = await join('a');
    var s = await hello(a['sessionToken']);
    final ws = sockets.last;
    final version = server.room.version;
    ws.add(jsonEncode(msg('session.ping', {}, id: 'p')));
    final pong = await next(s, 'session.pong');
    expect(pong['requestId'], 'p');
    expect(pong['payload']['serverTime'], isA<int>());
    expect(pong['stateVersion'], version);
    final ready = jsonEncode(
      msg('player.ready', {'isReady': true}, id: 'once'),
    );
    ws.add(ready);
    final ack = await next(s, 'room.action_result');
    await next(s, 'room.snapshot');
    await ws.close();
    await s.moveNext();
    server.lock(true);
    await api(
      'reconnect',
      key: a['sessionToken'],
      body: {'lastStateVersion': version},
    );
    s = await hello(a['sessionToken']);
    final now = server.room.version;
    sockets.last.add(ready);
    final replay = await next(s, 'room.action_result');
    expect(replay['stateVersion'], ack['stateVersion']);
    sockets.last.add(
      jsonEncode(msg('player.ready', {'isReady': false}, id: 'once')),
    );
    expect(
      (await next(s, 'session.error'))['payload']['errorCode'],
      'REQUEST_ID_CONFLICT',
    );
    sockets.last.add(
      jsonEncode(msg('room.sync', {'lastStateVersion': version}, id: 'sync')),
    );
    final snapshot = await next(s, 'room.snapshot');
    expect(snapshot['stateVersion'], now);
    expect(snapshot['payload']['isLocked'], isTrue);
    expect(snapshot['payload']['players'][0]['isReady'], isTrue);
    expect(server.room.players, hasLength(1));
  });
  test(
    'invalid envelopes, wrong versions, and oversize messages fail safely',
    () async {
      final a = await join('a');
      final s = await hello(a['sessionToken']);
      final ws = sockets.last;
      final v = server.room.version;
      final ping = msg('session.ping', {});
      for (final (raw, code) in [
        ('{', 'INVALID_REQUEST'),

        (jsonEncode({...ping, 'playerId': 'other'}), 'INVALID_REQUEST'),
        (jsonEncode(msg('unknown', {})), 'INVALID_REQUEST'),
        (
          jsonEncode(msg('room.sync', {'lastStateVersion': -1})),
          'INVALID_REQUEST',
        ),
        (
          jsonEncode(
            msg('game.action', {
              'matchId': 'old',
              'phaseId': 'old',
              'actionType': 'play',
              'params': {},
            }),
          ),
          'STALE_MATCH',
        ),
        (
          jsonEncode(msg('session.ping', {'playerId': 'other'})),
          'INVALID_REQUEST',
        ),
      ]) {
        ws.add(raw);
        expect((await next(s, 'session.error'))['payload']['errorCode'], code);
      }
      expect(server.room.version, v);
      ws.add('汉' * 6000);
      expect(
        (await next(s, 'session.error'))['payload']['errorCode'],
        'MESSAGE_TOO_LARGE',
      );
      await api('health');
      await hello(a['sessionToken']);
    },
  );
  test('unsupported handshake version rejected before binding', () async {
    final socket = await open();
    final s = StreamIterator(socket);
    socket.add(
      jsonEncode({
        ...msg('session.hello', {'sessionToken': 'secret'}),
        'protocolVersion': 2,
      }),
    );
    expect(
      (await next(s, 'session.error'))['payload']['errorCode'],
      'UNSUPPORTED_PROTOCOL',
    );
    expect(await s.moveNext(), isFalse);
  });
  test('HTTP recovery and WS authentication keep the same seat after two hours offline', () async {
    await server.stop();
    client.close(force: true);
    var now = 0;
    await startServer(const RealtimeConfig(), clock: () => now);
    final a = await join('a');
    final secret = a['sessionToken'] as String;
    final before = await hello(secret);
    sockets.last.add(jsonEncode(msg('player.ready', {'isReady': true})));
    await next(before, 'room.action_result');
    final version = (await next(before, 'room.snapshot'))['stateVersion'];
    await sockets.last.close();
    expect(await before.moveNext(), isFalse);
    expect(server.room.players.single.connected, isFalse);
    server.lock(true);
    now += const Duration(hours: 2).inMilliseconds;
    server.room.expire();
    final response = await api(
      'reconnect',
      key: secret,
      body: {'lastStateVersion': version},
    );
    expect(response['data']['playerId'], a['playerId']);
    expect(response['data']['reconnectWindowMs'], greaterThan(now));
    final ws = await open();
    final after = StreamIterator(ws);
    ws.add(
      jsonEncode(
        msg('session.hello', {
          'sessionToken': secret,
          'lastStateVersion': version,
        }),
      ),
    );
    final accepted = await next(after, 'session.accepted');
    expect(
      accepted['payload']['reconnectWindowMs'],
      response['data']['reconnectWindowMs'],
    );
    final snapshot = await next(after, 'room.snapshot');
    expect(snapshot['stateVersion'], greaterThan(version));
    expect(snapshot['payload']['isLocked'], isTrue);
    final player = (snapshot['payload']['players'] as List).single;
    expect(player['playerId'], a['playerId']);
    expect(player['isReady'], isTrue);
    expect(player['connectionStatus'], 'connected');
  });
}
