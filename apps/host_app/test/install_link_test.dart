import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/presentation/install_link.dart';

void main() {
  testWidgets(
    'scan keeps input on cancellation, rejects HTTPS and confirms HTTP',
    (tester) async {
      String? result, scan;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => InstallLinkDialog(scan: (_) async => scan),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('HTTP 游戏包直链'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'draft');
      Future<void> read() async {
        await tester.tap(find.text('扫描二维码'));
        await tester.pumpAndSettle();
      }

      await read();
      expect(find.text('draft'), findsOneWidget);
      scan = 'https://example.org/game.zip';
      await read();
      expect(find.text('二维码中没有有效的 HTTP 游戏包链接'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      scan = 'http://example.org/game.zip?v=1';
      await read();
      expect(find.text(scan), findsOneWidget);
      expect(result, isNull);
      await tester.tap(find.text('下载游戏包'));
      await tester.pumpAndSettle();
      expect(result, scan);
    },
  );
}
