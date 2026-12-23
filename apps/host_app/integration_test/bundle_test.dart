import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/main.dart' as app;
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('boots and checks the embedded player page twice on device', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('玩家页面已就绪'), findsOneWidget);
    await tester.tap(find.text('检查玩家页面'));
    await tester.pumpAndSettle();
    expect(find.text('玩家页面已就绪'), findsOneWidget);
  });
}
