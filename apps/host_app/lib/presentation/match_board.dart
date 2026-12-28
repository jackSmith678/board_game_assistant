import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';
import 'package:game_protocol/game_protocol.dart';

import 'package_board.dart';

class MatchBoard extends StatelessWidget {
  const MatchBoard({
    super.key,
    required this.gameHtml,
    this.me,
    required this.snapshot,
    required this.onPlay,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
    required this.onReturn,
  });
  final String gameHtml;
  final String? me;
  final Json snapshot;
  final ValueChanged<Play> onPlay;
  final VoidCallback onPause, onResume, onFinish, onReturn;
  @override
  Widget build(BuildContext context) {
    final paused = snapshot['status'] == 'paused';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PackageBoard(
          key: ValueKey(snapshot['matchId']),
          html: gameHtml,
          snapshot: snapshot,
          me: me,
          onPlay: onPlay,
        ),
        const SizedBox(height: 12),
        if (snapshot['status'] == 'finished') ...[
          FilledButton(onPressed: onReturn, child: const Text('返回大厅')),
          const Text('所有人重新准备后，即可再开一局。', textAlign: TextAlign.center),
        ] else
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: paused ? onResume : onPause,
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                label: Text(paused ? '继续游戏' : '暂停游戏'),
              ),
              TextButton(
                onPressed: onFinish,
                child: const Text(
                  '结束本局',
                  style: TextStyle(color: Color(0xffa33829)),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
