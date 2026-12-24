import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:game_common/game_common.dart';
import 'package:host_app/main.dart';

void main() {
  testWidgets(
    'room creation defaults to six, allows spectator and enforces capacity bounds',
    (tester) async {
      await tester.pumpWidget(HostApp(check: () async => 4, log: (_) {}));
      await tester.pumpAndSettle();
      expect(find.text('创建房间'), findsOneWidget);
      expect(find.text('6 人'), findsOneWidget);
      await tester.tap(find.text('仅主持'));
      await tester.pumpAndSettle();
      expect(find.textContaining('不占席位'), findsOneWidget);
      for (var i = 0; i < 7; i++) {
        await tester.tap(find.byTooltip('减少席位'));
        await tester.pump();
      }
      expect(find.text('2 人'), findsOneWidget);
    },
  );

  testWidgets('broken bundles explain that a new installation is required', (
    tester,
  ) async {
    await tester.pumpWidget(
      HostApp(
        check: () async => throw const AppFailure(FailureCode.invalidBundle),
        log: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('安装包缺少完整的玩家页面'), findsOneWidget);
    await tester.tap(find.text('重新检查'));
    await tester.pumpAndSettle();
    expect(find.textContaining('重新构建并安装'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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
