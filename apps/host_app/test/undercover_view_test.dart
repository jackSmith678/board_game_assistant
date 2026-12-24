import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:host_app/presentation/match_board.dart';

void main() {
  testWidgets(
    'a card is hidden until tapped and redacted on pause or background',
    (tester) async {
      final plays = <Play>[];
      Future<void> render(String status, {bool spectator = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MatchBoard(
                  snapshot: {
                    'players': [
                      for (int i = 1; i <= 3; i++)
                        {
                          'playerId': 'p$i',
                          'seatIndex': i - 1,
                          'nickname': '玩家$i',
                          'connectionStatus': 'connected',
                        },
                    ],
                    'status': status,
                    'phaseId': 'p',
                    'phase': 'describe',
                    'matchId': 'm',
                    'deadline': DateTime.now().millisecondsSinceEpoch + 45000,
                    'publicState': {
                      'round': 1,
                      'aliveIds': ['p1', 'p2', 'p3'],
                      'clues': {},
                      'speakerId': 'p1',
                      'candidateIds': [],
                      'submitted': 0,
                      'tallies': [],
                    },
                    'privateState': spectator
                        ? null
                        : {
                            'role': 'spy',
                            'word': '测试暗号',
                            'actions': ['describe'],
                            'targets': [],
                          },
                    'hostMode': spectator ? 'spectator' : 'player',
                  },
                  onPlay: plays.add,
                  onPause: () {},
                  onResume: () {},
                  onFinish: () {},
                  onReturn: () {},
                ),
              ),
            ),
          ),
        );
      }

      await render('playing');
      expect(find.text('测试暗号'), findsNothing);
      await tester.tap(find.text('查看我的暗号'));
      await tester.pump();
      expect(find.text('测试暗号'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text('测试暗号'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.enterText(find.byType(TextField), '这是一条线索');
      await tester.pump();
      await tester.ensureVisible(find.text('提交描述'));
      await tester.tap(find.text('提交描述'));
      await tester.pump();
      expect(plays.single.params, {'text': '这是一条线索'});
      await render('paused');
      expect(find.byType(TextField), findsNothing);
      expect(find.text('继续游戏'), findsOneWidget);
      await render('playing', spectator: true);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('查看我的暗号'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
