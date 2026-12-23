import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lan_poc/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real Flutter assets, local HTTP, echo, port contention and restart',
    (tester) async {
      app.main();
      await tester.pumpAndSettle();
      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => client.close(force: true));
      for (final conflict in [true, false]) {
        await tester.tap(find.text('占用 8080 测试备用端口'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('启动服务'));
        await tester.pumpAndSettle();
        for (var n = 0; n < 50 && find.text('停止服务').evaluate().isEmpty; n++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('停止服务'), findsOneWidget);
        final label = tester.widget<Text>(find.textContaining('监听端口 '));
        final port = int.parse(label.data!.split(' ').last);
        if (conflict) expect(port, isNot(8080));
        final base = 'http://127.0.0.1:$port';
        Future<String> read(String path) async {
          final r = await client.getUrl(Uri.parse('$base$path'));
          r.headers.set('accept', 'text/html');
          final reply = await r.close();
          expect(reply.statusCode, 200, reason: path);
          return utf8.decodeStream(reply);
        }

        final home = await read('/');
        expect(await read('/check/nested'), home);
        expect(home, contains('同桌'));
        final assets = RegExp(r'(?:src|href)="(/[^"]+)"').allMatches(home);
        expect(assets.length, greaterThanOrEqualTo(3));
        for (final a in assets) {
          expect(await read(a[1]!), isNotEmpty);
        }
        final ws = await WebSocket.connect(
          'ws://127.0.0.1:$port/ws',
          headers: {'Origin': base},
          customClient: client,
        );
        const message = '{"type":"probe","seq":42}';
        ws.add(message);
        expect(await ws.first.timeout(const Duration(seconds: 5)), message);
        await ws.close();
        await tester.pumpAndSettle();
        expect(find.textContaining('已回送 #42'), findsOneWidget);
        await tester.tap(find.text('停止服务'));
        await tester.pumpAndSettle();
        for (var n = 0; n < 50 && find.text('启动服务').evaluate().isEmpty; n++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('启动服务'), findsOneWidget);
      }
    },
  );
}
