import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:host_app/main.dart' as app;
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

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
    final actions = data['privateState']?['actions'] as List?;
    if (actions == null ||
        actions.isEmpty ||
        !acted.add(data['phaseId'] as String)) {
      return;
    }
    if (actions.contains('answer')) {
      // Socket callbacks can run while the widget tester is pumping a frame.
      if (data['hostViewState'] != null ||
          data['publicState']['correctIndex'] != null) {
        throw StateError('Unexpected host view or answer during a question');
      }
      send('game.action', {
        'matchId': data['matchId'],
        'phaseId': data['phaseId'],
        'actionType': 'answer',
        'params': {'index': seat % 4},
      });
      return;
    }
    final describe = actions.contains('describe');
    send('game.action', {
      'matchId': data['matchId'],
      'phaseId': data['phaseId'],
      'actionType': describe ? 'describe' : 'abstain',
      'params': describe ? {'text': '桌边线索$seat'} : <String, String>{},
    });
  });
  send('session.hello', {'sessionToken': seatData['sessionToken']});
  return ws;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('both installed games finish and reset in each host mode', (
    tester,
  ) async {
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
    for (final title in ['词间暗号', '五题小赛']) {
      final quiz = title == '五题小赛';
      await press(title);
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
          for (var i = playing ? 1 : 0; i < 3; i++) {
            peers.add(await _join('http://127.0.0.1:$port', pin, i));
          }
          await waitFor(find.textContaining('全部就绪'));
          await press('开始游戏');
          if (quiz) {
            final option = find.byKey(const ValueKey('answer-0'));
            if (playing) {
              for (var i = 1; i <= 5; i++) {
                await waitFor(find.text('五题小赛 · 第 $i / 5 题'));
                await waitFor(option);
                await tester.ensureVisible(option);
                await tester.pumpAndSettle();
                await tester.tap(option);
                await tester.pumpAndSettle();
              }
            } else {
              expect(option, findsNothing);
            }
            await waitFor(find.text('返回大厅'));
            expect(find.textContaining('正确答案'), findsOneWidget);
          } else if (playing) {
            await press('查看我的暗号');
            await press('暂停游戏');
            expect(find.textContaining('立即遮住'), findsNothing);
            await press('继续游戏');
            final input = find.byType(TextField);
            await tester.ensureVisible(input);
            await tester.enterText(input, '房主线索');
            await tester.pumpAndSettle();
            await press('提交描述');
            await press('弃票');
          } else {
            expect(find.text('查看我的暗号'), findsNothing);
          }
          if (!quiz) await waitFor(find.text('本局平局'));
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
    }
    await press('游戏详情、内容与历史');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -750));
    await tester.pumpAndSettle();
    await waitFor(find.text('清除全部历史'));
    expect(find.textContaining('五题小赛 · 最高'), findsAtLeastNWidgets(2));
    expect(find.textContaining('词间暗号 · 平局'), findsAtLeastNWidgets(2));
  });
}
