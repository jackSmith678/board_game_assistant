import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';
import 'package:game_protocol/game_protocol.dart';

import 'package_board.dart';

part 'quiz_panel.dart';

const _ink = Color(0xff123f38);
const _gold = Color(0xffffdf91);
const _muted = Color(0xff506d63);
const _sage = Color(0xffe8f1eb);
const _title = TextStyle(
  fontSize: 18,
  fontWeight: FontWeight.w700,
  color: _ink,
);
const _hint = TextStyle(fontSize: 14, color: _muted, height: 1.5);
const _space = SizedBox(height: 12);

/// A pair of offset cards with a single open eye. Drawn locally at any size.
class CardMark extends CustomPainter {
  const CardMark();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 82, size.height / 70);
    final fill = Paint();
    void card(double x, double y, double rotation, Color color) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rotation);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-20, -27, 40, 54),
          const Radius.circular(7),
        ),
        fill..color = color,
      );
      canvas.restore();
    }

    card(30, 34, -.24, const Color(0xff83c2a6));
    card(49, 36, .16, _gold);
    canvas.translate(49, 36);
    canvas.rotate(.16);
    canvas.drawPath(
      Path()
        ..moveTo(-15, 0)
        ..quadraticBezierTo(0, -19, 15, 0)
        ..quadraticBezierTo(0, 19, -15, 0)
        ..close(),
      fill..color = _ink,
    );
    canvas.drawCircle(Offset.zero, 5, fill..color = _gold);
    canvas.drawCircle(Offset.zero, 2.5, fill..color = _ink);
    for (final d in [-1.0, 1.0]) {
      canvas.drawCircle(Offset(12 * d, 19 * d), 2, fill);
    }
  }

  @override
  bool shouldRepaint(CardMark oldDelegate) => false;
}

class MatchBoard extends StatefulWidget {
  const MatchBoard({
    super.key,
    this.gameHtml,
    this.me,
    required this.snapshot,
    required this.onPlay,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
    required this.onReturn,
  });
  final String? gameHtml, me;
  final Json snapshot;
  final ValueChanged<Play> onPlay;
  final VoidCallback onPause, onResume, onFinish, onReturn;
  @override
  State<MatchBoard> createState() => _MatchBoardState();
}

class _MatchBoardState extends State<MatchBoard> with WidgetsBindingObserver {
  final _text = TextEditingController();
  Timer? _cover;
  bool _revealed = false;
  String? _target;
  Json get snap => widget.snapshot;
  Json get board => snap['publicState'] as Json;
  Json? get card => snap['privateState'] as Json?;
  List get living => board['aliveIds'] as List;
  List<Json> get players => (snap['players'] as List).cast<Json>();
  String name(Object? id) =>
      players.where((s) => s['playerId'] == id).firstOrNull?['nickname']
          as String? ??
      '已离开';
  bool get paused => snap['status'] == 'paused';
  bool get finished => snap['status'] == 'finished';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cover?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MatchBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prior = oldWidget.snapshot;
    if (prior['phaseId'] != snap['phaseId'] ||
        prior['matchId'] != snap['matchId'] ||
        paused ||
        finished ||
        card == null) {
      _target = null;
      _revealed = false;
      _cover?.cancel();
      _text.clear();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _revealed) _hide();
  }

  void _hide() {
    _cover?.cancel();
    setState(() => _revealed = false);
  }

  void _flip() {
    if (_revealed) return _hide();
    setState(() => _revealed = true);
    _cover = Timer(const Duration(seconds: 6), _hide);
  }

  void _send(Play action) {
    _hide();
    FocusScope.of(context).unfocus();
    widget.onPlay(action);
  }

  Widget _panel(List<Widget> body, {Color color = Colors.white}) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: body,
    ),
  );
  Widget _button(String label, VoidCallback? onTap) => FilledButton(
    style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
    onPressed: onTap,
    child: Text(label),
  );

  String get _headline {
    if (paused) return '已暂停';
    if (finished) {
      return switch (snap['result']['winner']) {
        'civilian' => '普通方获胜',
        'spy' => '卧底获胜',
        'draw' => '本局平局',
        _ => '本局已中止',
      };
    }
    if (snap['phase'] == 'describe') return '轮到 ${name(board['speakerId'])} 描述';
    return snap['phase'] == 'runoff' ? '平票加投' : '匿名投票';
  }

  Widget _banner() => _panel([
    Row(
      children: [
        Expanded(
          child: Text(
            '词间暗号   /   第 ${board['round']} 轮',
            style: const TextStyle(color: _gold, fontWeight: FontWeight.w700),
          ),
        ),
        if (!finished)
          _Countdown(
            deadline: snap['deadline'],
            remaining: snap['remainingMs'],
          ),
      ],
    ),
    _space,
    Text(
      _headline,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: 25,
      ),
    ),
    const SizedBox(height: 6),
    Text(
      finished
          ? _reason(snap['result']['reason'])
          : paused
          ? '恢复后将按剩余时间继续。'
          : snap['phase'] == 'describe'
          ? '${living.length} 人在场  ·  依座次轮流描述'
          : '${board['submitted']} / ${living.length} 人已提交  ·  超时视为弃票',
      style: const TextStyle(color: Color(0xffc9e5d9), height: 1.45),
    ),
  ], color: const Color(0xff124d42));

  String _reason(String? value) => switch (value) {
    'found' => '卧底已出局。',
    'parity' => '卧底人数已达到普通玩家人数。',
    'tie' => '加投后仍然平票。',
    'abstained' => '本轮全部弃票。',
    'empty' => '没有存活玩家，未公开答案。',
    _ => '房主结束了本局，未公开答案。',
  };

  Widget _myCard() => _panel([
    Row(
      children: [
        const CustomPaint(size: Size(65, 56), painter: CardMark()),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _revealed ? (card!['role'] == 'spy' ? '卧底' : '普通玩家') : '仅自己可见',
                style: _hint,
              ),
              Text(_revealed ? card!['word'] : '我的身份与词语', style: _title),
            ],
          ),
        ),
      ],
    ),
    _space,
    OutlinedButton(
      onPressed: _flip,
      child: Text(_revealed ? '立即遮住 · 6 秒后自动隐藏' : '查看我的暗号'),
    ),
  ], color: const Color(0xfffff2d3));

  Widget _action() {
    final actions = card!['actions'] as List;
    if (actions.contains('describe')) {
      return _panel([
        const Text('你的描述', style: _title),
        _space,
        TextField(
          controller: _text,
          maxLines: 2,
          maxLength: 80,
          enableSuggestions: false,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: '说一条线索，不要直接说出暗号',
            border: OutlineInputBorder(),
          ),
        ),
        _button(
          '提交描述',
          _text.text.trim().isEmpty || _text.text.runes.length > 80
              ? null
              : () => _send(Play('describe', {'text': _text.text.trim()})),
        ),
      ]);
    }
    if (actions.contains('vote')) {
      return _panel([
        const Text('你认为谁是卧底？', style: _title),
        const Text('投出后无法修改。', style: _hint),
        _space,
        for (final id in card!['targets'] as List)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: OutlinedButton.icon(
              icon: Icon(
                _target == id
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
              ),
              onPressed: () => setState(() => _target = id),
              label: Text(name(id)),
              style: OutlinedButton.styleFrom(
                backgroundColor: _target == id ? _sage : null,
                minimumSize: const Size(0, 46),
              ),
            ),
          ),
        _space,
        _button(
          '确认投票',
          _target == null
              ? null
              : () => _send(Play('vote', {'targetPlayerId': _target})),
        ),
        if (actions.contains('abstain'))
          TextButton(
            onPressed: () => _send(const Play('abstain', {})),
            child: const Text('弃票'),
          ),
      ]);
    }
    return _panel([
      Text(
        snap['phase'] == 'describe' ? '请听取其他玩家的描述。' : '已提交，等待其他人投票。',
        style: _hint,
      ),
    ]);
  }

  Widget _roster() {
    final clues = board['clues'] as Map;
    return _panel([
      const Text('本轮线索', style: _title),
      for (final p in players) ...[
        const Divider(height: 24),
        Text(
          '${p['seatIndex'] + 1}   ${p['nickname']}${_status(p)}',
          style: const TextStyle(color: _ink, fontWeight: FontWeight.bold),
        ),
        if (clues.containsKey(p['playerId']))
          Text(clues[p['playerId']] ?? '超时跳过', style: _hint),
      ],
    ]);
  }

  String _status(Json p) {
    final id = p['playerId'];
    if ((snap['departedIds'] as List?)?.contains(id) ?? false) {
      return '  ·  已离开';
    }
    if (!living.contains(id)) return '  ·  已出局';
    if (p['connectionStatus'] == 'disconnected') return '  ·  离线';
    if (board['speakerId'] == id) return '  ·  描述中';
    if (!finished &&
        snap['phase'] == 'runoff' &&
        (board['candidateIds'] as List).contains(id)) {
      return '  ·  加投候选';
    }
    return '';
  }

  Widget _history() => _panel([
    const Text('投票记录', style: _title),
    for (final t in (board['tallies'] as List).reversed) ...[
      const Divider(height: 22),
      Text(
        '第 ${t['round']} 轮${t['runoff'] ? '加投' : ''}  ·  ${t['eliminatedId'] == null ? '无人出局' : '${name(t['eliminatedId'])} 出局'}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      Text(
        [
          for (final e in (t['counts'] as Map).entries)
            '${name(e.key)} ${e.value} 票',
          '弃票 ${t['abstained']} 票',
        ].join('   '),
        style: _hint,
      ),
    ],
  ]);

  @override
  Widget build(BuildContext context) {
    final result = snap['result'] as Json?;
    final html = widget.gameHtml;
    final quiz = snap['gameId'] == 'quiz_original';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (html != null)
          PackageBoard(
            key: ValueKey(snap['matchId']),
            html: html,
            snapshot: snap,
            me: widget.me,
            onPlay: widget.onPlay,
          )
        else if (quiz)
          _QuizPanel(snapshot: snap, onPlay: _send)
        else
          _banner(),
        if (finished) ...[
          if (html == null && result?['spyId'] != null)
            _panel([
              const Text('揭晓暗号', style: _title),
              _space,
              Text(
                '卧底  ·  ${name(result!['spyId'])}    ${result['spyWord']}',
                style: _title,
              ),
              const SizedBox(height: 6),
              Text('其余玩家  ·  ${result['commonWord']}', style: _title),
            ]),
          _button('返回大厅', widget.onReturn),
          const Text(
            '所有人重新准备后，即可再开一局。',
            textAlign: TextAlign.center,
            style: _hint,
          ),
          _space,
        ] else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: paused ? widget.onResume : widget.onPause,
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                label: Text(paused ? '继续游戏' : '暂停游戏'),
              ),
              TextButton(
                onPressed: widget.onFinish,
                child: const Text(
                  '结束本局',
                  style: TextStyle(color: Color(0xffa33829)),
                ),
              ),
            ],
          ),
          _space,
          if (html == null && !quiz && !paused && card != null) ...[
            _myCard(),
            _action(),
          ] else if (html == null && !quiz && !paused)
            _panel([
              Text(
                snap['hostMode'] == 'spectator'
                    ? '仅主持 · 你可以管理对局，身份与暗号由玩家自己查看。'
                    : '你已出局，可以继续旁观和管理对局。',
                style: _hint,
              ),
            ]),
        ],
        if (html != null)
          const SizedBox(height: 12)
        else if (quiz)
          _QuizScores(board: board, name: name)
        else ...[
          _roster(),
          if ((board['tallies'] as List).isNotEmpty) _history(),
        ],
      ],
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({this.deadline, this.remaining});
  final int? deadline, remaining;
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: Stream.periodic(const Duration(seconds: 1), (n) => n),
    builder: (context, _) {
      final ms =
          remaining ?? (deadline ?? 0) - DateTime.now().millisecondsSinceEpoch;
      return Text(
        '${math.max(0, (ms / 1000).ceil())} 秒',
        style: const TextStyle(
          color: _gold,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      );
    },
  );
}
