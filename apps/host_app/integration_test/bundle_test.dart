import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/main.dart' as app;
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('boots and checks the embedded player page twice on device', (
    tester,
  ) async {
    // An idle frame does not mean the native asset reads have completed.
    Future<void> expectReady() async {
      final busy = find.text('正在检查玩家页面');
      await tester.pump();
      for (var i = 0; i < 65 && busy.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(busy, findsNothing, reason: 'Player page check timed out');
      expect(find.text('无法读取玩家页面'), findsNothing);
      expect(find.text('玩家页面已就绪'), findsOneWidget);
    }

    app.main();
    await expectReady();
    final button = find.text('检查玩家页面');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await expectReady();
  });
}
