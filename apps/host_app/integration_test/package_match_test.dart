import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:host_app/infrastructure/local_library.dart';
import 'package:host_app/main.dart' as app;
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'fixture.dart';

/// A browser peer using only the public HTTP and WebSocket endpoints.
Future<WebSocket> _join(String origin, String pin, int seat) async {
  final client = HttpClient();
  Future<Json> request(String path, [Json? body]) async {
    final req = await client.openUrl(
      body == null ? 'GET' : 'POST',
      Uri.parse('$origin/api/$path'),
    );
    req.headers.set('Authorization', 'Bearer $pin');
    req.headers.set('Origin', origin);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
    }
    final response = await req.close();
    final message =
        jsonDecode(await response.transform(utf8.decoder).join()) as Json;
    if (message['errorCode'] != null) fail(message['errorCode'] as String);
    return message['data'] as Json;
  }

  final Json seatData;
  final String room;
  try {
    room = (await request('room'))['roomId'] as String;
    seatData = await request('join', {
      'requestId': 'join$seat',
      'protocolVersion': 1,
      'roomId': room,
      'nickname': '同伴$seat',
      'avatarId': 'star',
    });
  } finally {
    client.close(force: true);
  }
  final ws = await WebSocket.connect(
    '${origin.replaceFirst('http:', 'ws:')}/ws',
    headers: {'Origin': origin},
  );
  var seq = 0;
  final acted = <String>{};
  void send(String type, Json payload) {
    ws.add(
      jsonEncode({
        'protocolVersion': 1,
        'roomId': room,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'type': type,
        'requestId': 'peer$seat-${++seq}',
        'payload': payload,
      }),
    );
  }

  ws.listen((raw) {
    final frame = jsonDecode(raw as String) as Json;
    final data = frame['payload'] as Json;
    if (frame['type'] == 'session.error') fail(data['errorCode'] as String);
    if (frame['type'] == 'session.accepted') {
      send('player.ready', {'isReady': true});
    }
    if (frame['type'] != 'room.snapshot' || data['status'] != 'playing') return;
    if (data['privateState']?['canTap'] != true ||
        !acted.add(data['phaseId'] as String)) {
      return;
    }
    send('game.action', {
      'matchId': data['matchId'],
      'phaseId': data['phaseId'],
      'actionType': 'tap',
      'params': <String, String>{},
    });
  });
  send('session.hello', {'sessionToken': seatData['sessionToken']});
  return ws;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('installed package finishes and resets in both host modes', (
    tester,
  ) async {
    final lib = await LocalLibrary.open();
    await installFixture(lib);
    final game = lib.current!.metadata;
    final seats = 3.clamp(game.min, game.max);
    await lib.close();
    app.main();
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsOneWidget);
    }

    Future<void> press(String label) async {
      final finder = find.text(label);
      await waitFor(finder);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpAndSettle();
    await waitFor(find.text('玩家页面已就绪'));
    await waitFor(find.text('${6.clamp(game.min, game.max)} 人'));
    for (final playing in [true, false]) {
      final peers = <WebSocket>[];
      try {
        await press(playing ? '参与游戏' : '仅主持');
        await press('创建房间');
        await waitFor(find.byType(QrImageView));
        final fields = tester
            .widgetList<SelectableText>(find.byType(SelectableText))
            .map((t) => t.data)
            .whereType<String>();
        final pin = fields.singleWhere(
          (v) => RegExp(r'^[0-9]{6}$').hasMatch(v),
        );
        final port = Uri.parse(
          fields.singleWhere((v) => v.startsWith('http://')),
        ).port;
        if (playing) await press('准备');
        for (var i = playing ? 1 : 0; i < seats; i++) {
          peers.add(await _join('http://127.0.0.1:$port', pin, i));
        }
        await waitFor(find.textContaining('全部就绪'));
        await press('开始游戏');
        await waitFor(find.byType(WebViewWidget));
        final screen = MediaQuery.of(tester.element(find.byType(Scaffold)));
        final size = tester.getSize(find.byType(WebViewWidget));
        expect(
          size.width,
          closeTo(screen.size.width - screen.padding.horizontal, 1),
        );
        expect(
          size.height,
          closeTo(screen.size.height - screen.padding.vertical, 1),
        );
        expect(find.text('关闭房间'), findsNothing);
        expect(find.text('返回大厅'), findsNothing);
        final menu = find.byTooltip('平台菜单');
        await waitFor(menu);
        if (playing) {
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await press('暂停游戏');
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await press('继续游戏');
        }
        // The relay fixture has a single tap action. Other fixtures exercise
        // the platform's manual settlement without depending on their HTML.
        if (game.id != 'demo.relay') {
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await press('结束本局');
          await press('确认结束');
        } else if (playing) {
          final web = tester
              .widget<WebViewWidget>(find.byType(WebViewWidget))
              .platform
              .params
              .controller;
          for (var i = 0; i < 80; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            if ((await web.runJavaScriptReturningResult(
                  "document.querySelector('button')?.disabled === false",
                )).toString() ==
                'true') {
              await web.runJavaScript(
                "document.querySelector('button').click()",
              );
              break;
            }
          }
        }
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await waitFor(find.text('返回大厅'));
        await press('返回大厅');
        expect(find.text('全部就绪，开局后将锁定本局名单。'), findsNothing);
        await press('关闭房间');
        await press('确认关闭');
        await waitFor(find.text('创建房间'));
      } finally {
        for (final peer in peers) {
          await peer.close();
        }
      }
    }
    await press('游戏库与历史');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -750));
    await tester.pumpAndSettle();
    await waitFor(find.text('清除全部历史'));
    expect(find.textContaining('${game.name} · 对局结束'), findsAtLeastNWidgets(2));
  });
}
