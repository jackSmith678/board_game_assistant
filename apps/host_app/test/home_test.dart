import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:game_common/game_common.dart';
import 'package:host_app/main.dart';

void main() {
  testWidgets('shows failure, retries and reports only typed events', (
    tester,
  ) async {
    var attempts = 0;
    final events = <AppEvent>[];
    await tester.pumpWidget(
      HostApp(
        check: () async {
          if (++attempts == 1) throw Exception('private test detail');
          return 4;
        },
        log: events.add,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('private'), findsNothing);
    expect(find.text('重新检查'), findsOneWidget);
    await tester.tap(find.text('重新检查'));
    await tester.pumpAndSettle();
    expect(find.text('玩家页面已就绪'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(events, [AppEvent.assetsUnavailable, AppEvent.assetsReady]);
  });
}
