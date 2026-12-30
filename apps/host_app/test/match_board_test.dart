import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/presentation/match_board.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets('full-screen board stays mounted behind live platform controls', (
    tester,
  ) async {
    final calls = <String>[];
    const game = ValueKey('game');
    Future<void> show(String status) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MatchBoard(
            roomCode: '123456',
            invitation: 'http://192.168.1.5:8080/#join=example',
            snapshot: {
              'gameName': '示例游戏',
              'gameRules': '依次操作',
              'status': status,
              'players': [
                {'nickname': '测试玩家', 'connectionStatus': 'connected'},
              ],
            },
            onPause: () => calls.add('pause'),
            onResume: () => calls.add('resume'),
            onFinish: () => calls.add('finish'),
            onReturn: () => calls.add('return'),
            onClose: () => calls.add('close'),
            child: GestureDetector(
              key: game,
              behavior: HitTestBehavior.opaque,
              onTap: () => calls.add('play'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final menu = find.byTooltip('平台菜单');
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await show('playing');
    final board = tester.element(find.byKey(game));
    expect(
      tester.getSize(find.byKey(game)),
      tester.view.physicalSize / tester.view.devicePixelRatio,
    );
    expect(find.text('暂停游戏'), findsNothing);
    await tap(find.byKey(game));
    await tester.drag(menu, const Offset(-650, 200));
    await tester.pumpAndSettle();
    expect(tester.getCenter(menu).dx, lessThan(60));
    expect(find.text('暂停游戏'), findsNothing);
    await tap(menu);
    expect(find.text('房间 123456'), findsOneWidget);
    expect(find.text('关闭房间'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    await tap(find.text('玩家重连'));
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('http://192.168.1.5:8080'), findsOneWidget);
    expect(tester.element(find.byKey(game)), same(board));
    await tap(find.text('玩家重连'));
    await tap(find.text('暂停游戏'));
    await show('paused');
    await tap(menu);
    await tap(find.text('继续游戏'));
    await show('playing');
    await tap(menu);
    await tap(find.text('结束本局'));
    await tap(menu);
    await show('finished');
    expect(find.text('暂停游戏'), findsNothing);
    expect(tester.element(find.byKey(game)), same(board));
    await tap(find.text('返回大厅'));
    expect(calls, ['play', 'pause', 'resume', 'finish', 'return']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭菜单'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭菜单'), findsNothing);
    expect(calls, isNot(contains('close')));
  });
}
