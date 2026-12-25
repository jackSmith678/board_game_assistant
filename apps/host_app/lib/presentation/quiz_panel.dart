part of 'match_board.dart';

class _QuizPanel extends StatelessWidget {
  const _QuizPanel({required this.snapshot, required this.onPlay});
  final Json snapshot;
  final ValueChanged<Play> onPlay;
  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final board = s['publicState'] as Json;
    final card = s['privateState'] as Json?;
    final scores = board['scores'] as Map;
    final choices = board['choices'] as List;
    final correct = board['correctIndex'];
    final result = s['result'] as Json?;
    final paused = s['status'] == 'paused';
    final answering =
        !paused &&
        result == null &&
        (card?['actions'] as List?)?.contains('answer') == true;
    final String title;
    if (result != null) {
      if (result['reason'] == 'complete') {
        final n = (result['winnerIds'] as List).length;
        title = n > 1 ? '$n 人并列第一' : '最高得分 ${result['best']} 分';
      } else {
        title = '本局已中止';
      }
    } else if (paused) {
      title = '已暂停';
    } else if (correct != null) {
      title = '答案揭晓';
    } else {
      title = '${board['submitted']} / ${scores.length} 人已提交';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: const Color(0xff124d42),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '五题小赛 · 第 ${board['number']} / ${board['total']} 题',
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (result == null)
                    _Countdown(
                      deadline: s['deadline'],
                      remaining: s['remainingMs'],
                    ),
                ],
              ),
              _space,
              Text(
                title,
                style: const TextStyle(
                  fontSize: 24,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        if (!paused && result?['winner'] != 'aborted') ...[
          Text(board['prompt'], style: _title),
          _space,
          for (var i = 0; i < choices.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                key: answering ? ValueKey('answer-$i') : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  disabledForegroundColor: _ink,
                  backgroundColor: correct == i
                      ? _sage
                      : card?['selected'] == i
                      ? const Color(0xfffff2d3)
                      : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: answering
                    ? () => onPlay(Play('answer', {'index': i}))
                    : null,
                child: Text(
                  "${'ABCD'[i]}   ${choices[i]}${card?['selected'] == i ? '  · 已选' : ''}",
                ),
              ),
            ),
          Text(
            correct != null
                ? '正确答案  ${'ABCD'[correct]} · ${choices[correct]}'
                : answering
                ? '点选即提交，提交后不能修改。'
                : card == null
                ? '仅主持 · 等待玩家作答。'
                : '已提交，等待揭晓。',
            style: _hint,
          ),
        ] else
          Text(paused ? '继续游戏后将按剩余时间计时。' : '未揭晓的答案不会公开。', style: _hint),
        _space,
      ],
    );
  }
}

class _QuizScores extends StatelessWidget {
  const _QuizScores({required this.board, required this.name});
  final Json board;
  final String Function(Object?) name;
  @override
  Widget build(BuildContext context) {
    final scores = Map<String, int>.from(board['scores'] as Map);
    final ids = scores.keys.toList()
      ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('积分榜', style: _title),
            for (final id in ids) ...[
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(child: Text(name(id), style: _hint)),
                  Text(
                    '${scores[id]} 分',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
