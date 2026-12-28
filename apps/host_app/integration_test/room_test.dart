import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/infrastructure/local_library.dart';
import 'package:host_app/main.dart' as app;
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'host creates, locks, changes mode, closes and reopens a fresh lobby',
    (tester) async {
      final lib = await LocalLibrary.open();
      await installFixture(lib);
      await lib.close();
      app.main();
      Future<void> press(String label) async {
        final finder = find.text(label);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 65 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(finder, findsOneWidget);
      }

      await tester.pumpAndSettle();
      await waitFor(find.text('玩家页面已就绪'));
      await waitFor(find.text('6 人'));
      await press('创建房间');
      await waitFor(find.byType(QrImageView));
      expect(find.textContaining('1 / 6'), findsOneWidget);
      final pin = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((text) => text.data)
          .whereType<String>()
          .singleWhere((text) => RegExp(r'^[0-9]{6}$').hasMatch(text));
      expect(find.textContaining('房间  $pin'), findsNothing);
      expect(find.textContaining('6 位加入凭证'), findsOneWidget);
      await press('锁定房间');
      expect(find.text('解锁房间'), findsOneWidget);
      await press('准备');
      await press('切换为仅主持');
      await press('仅主持');
      expect(find.textContaining('0 / 6'), findsOneWidget);
      await press('关闭房间');
      await press('确认关闭');
      await waitFor(find.text('创建房间'));
      await press('仅主持');
      await press('创建房间');
      await waitFor(find.byType(QrImageView));
      expect(find.textContaining('0 / 6'), findsOneWidget);
      expect(find.text('锁定房间'), findsOneWidget);
      await press('关闭房间');
      await press('确认关闭');
      await waitFor(find.text('创建房间'));
      expect(find.byType(SelectableText), findsNothing);
    },
  );
}
