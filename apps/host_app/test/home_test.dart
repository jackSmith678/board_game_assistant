import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_common/game_common.dart';
import 'package:host_app/main.dart';

void main() {
  testWidgets('empty library exposes import actions and never starts a room', (
    tester,
  ) async {
    await tester.pumpWidget(HostApp(check: () async => 4, log: (_) {}));
    await tester.pumpAndSettle();
    expect(find.text('导入 ZIP'), findsOneWidget);
    expect(find.text('通过链接安装'), findsOneWidget);
    expect(find.textContaining('还没有游戏'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.text('重试加载资料库'), findsOneWidget);
  });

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
