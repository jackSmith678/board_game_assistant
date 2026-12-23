import 'package:flutter_test/flutter_test.dart';
import 'package:lan_poc/main.dart';

void main() {
  testWidgets('the dashboard starts idle with an explicit start action', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    expect(find.text('启动服务'), findsOneWidget);
    expect(find.text('停止服务'), findsNothing);
  });
}
