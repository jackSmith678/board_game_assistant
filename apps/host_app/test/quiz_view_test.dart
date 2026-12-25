import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:host_app/presentation/match_board.dart';

void main() {
  testWidgets(
    'quiz controls only appear for an eligible player and use server scoring',
    (tester) async {
      final plays = <Play>[];
      Future<void> render({bool spectate = false, bool reveal = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MatchBoard(
                  snapshot: {
                    'gameId': 'quiz_original',
                    'phase': reveal ? 'reveal' : 'question',
                    'status': 'playing',
                    'hostMode': spectate ? 'spectator' : 'player',
                    'matchId': 'm',
                    'phaseId': reveal ? 'r' : 'q',
                    'players': [
                      {'playerId': 'p', 'nickname': '小松'},
                      {'playerId': 't', 'nickname': '小满'},
                    ],
                    'privateState': spectate
                        ? null
                        : {
                            'actions': [if (!reveal) 'answer'],
                            'selected': reveal ? 1 : null,
                          },
                    'publicState': {
                      'number': 1,
                      'total': 5,
                      'prompt': '哪个是偶数？',
                      'choices': ['一', '二', '三', '五'],
                      'scores': {'p': reveal ? 1 : 0, 't': 0},
                      'submitted': 0,
                      if (reveal) 'correctIndex': 1,
                    },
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

      await render();
      expect(find.text('哪个是偶数？'), findsOneWidget);
      final option = find.byKey(const ValueKey('answer-1'));
      await tester.ensureVisible(option);
      await tester.tap(option);
      expect(plays.single.params, {'index': 1});
      await render(spectate: true);
      expect(option, findsNothing);
      expect(find.textContaining('正确答案'), findsNothing);
      await render(reveal: true);
      expect(find.textContaining('正确答案'), findsOneWidget);
      expect(option, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
