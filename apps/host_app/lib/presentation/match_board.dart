import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_protocol/game_protocol.dart';

import 'room_qr.dart';

/// 对局期间保持游戏页面挂载，平台操作只在抽屉里显示。
class MatchBoard extends StatefulWidget {
  const MatchBoard({
    super.key,
    required this.child,
    required this.roomCode,
    required this.snapshot,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
    required this.onReturn,
    required this.onClose,
    this.invitation,
    this.notices = const [],
    this.networkHelp = const [],
  });

  final Widget child;
  final String roomCode;
  final String? invitation;
  final Json snapshot;
  final VoidCallback onPause, onResume, onFinish, onReturn, onClose;
  final List<Widget> notices, networkHelp;

  @override
  State<MatchBoard> createState() => _MatchBoardState();
}

class _MatchBoardState extends State<MatchBoard> {
  final _scaffold = GlobalKey<ScaffoldState>();

  Future<void> _fullscreen(bool enabled) async {
    // Android 16 强制使用 edge-to-edge，由原生窗口控制系统栏的显隐。
    if (Platform.isAndroid) {
      try {
        await const MethodChannel('host_app/device')
            .invokeMethod<void>('matchFullscreen', enabled);
        return;
      } on MissingPluginException {
        // 旧版宿主仍可使用 Flutter 的系统栏接口。
      }
    }
    await SystemChrome.setEnabledSystemUIMode(
      enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  @override
  void initState() {
    super.initState();
    _fullscreen(true);
  }

  @override
  void dispose() {
    _fullscreen(false);
    super.dispose();
  }

  void _toggleMenu() {
    final scaffold = _scaffold.currentState!;
    if (scaffold.isEndDrawerOpen) {
      scaffold.closeEndDrawer();
    } else {
      scaffold.openEndDrawer();
    }
  }

  void _run(VoidCallback action) {
    _scaffold.currentState!.closeEndDrawer();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.snapshot;
    final paused = view['status'] == 'paused';
    final finished = view['status'] == 'finished';
    final status = switch (view['status']) {
      'finished' => '已结束',
      'paused' => '已暂停',
      _ => '游戏中',
    };
    final players = (view['players'] as List).cast<Json>();
    final online = players
        .where((p) => p['connectionStatus'] == 'connected')
        .length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _toggleMenu();
      },
      child: Scaffold(
        key: _scaffold,
        endDrawerEnableOpenDragGesture: false,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              _MenuButton(
                onPressed: _toggleMenu,
                highlight: paused || finished || widget.notices.isNotEmpty,
              ),
            ],
          ),
        ),
        endDrawer: Drawer(
          semanticLabel: '平台菜单',
          backgroundColor: const Color(0xfff7f6ef),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '房间 ${widget.roomCode}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭菜单',
                        onPressed: _toggleMenu,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Text('${view['gameName']} · $status'),
                  const SizedBox(height: 20),
                  ...widget.notices,
                  if (finished) ...[
                    FilledButton.icon(
                      onPressed: () => _run(widget.onReturn),
                      icon: const Icon(Icons.meeting_room_outlined),
                      label: const Text('返回大厅'),
                    ),
                    const Text('所有人重新准备后，即可再开一局。', textAlign: TextAlign.center),
                  ] else ...[
                    FilledButton.icon(
                      onPressed: () =>
                          _run(paused ? widget.onResume : widget.onPause),
                      icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                      label: Text(paused ? '继续游戏' : '暂停游戏'),
                    ),
                    OutlinedButton(
                      onPressed: () => _run(widget.onFinish),
                      child: const Text('结束本局'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('本桌玩家 · $online/${players.length} 在线'),
                    children: [
                      for (final p in players)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${p['nickname']}'),
                          trailing: Text(
                            p['connectionStatus'] == 'connected' ? '在线' : '离线',
                          ),
                        ),
                    ],
                  ),
                  if (widget.invitation case final link?)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('玩家重连'),
                      childrenPadding: const EdgeInsets.only(bottom: 16),
                      children: [
                        const Text('误关页面的玩家可用入座时的浏览器扫码，或重新打开原地址恢复席位。'),
                        const SizedBox(height: 12),
                        RoomQr(link: link),
                        const SizedBox(height: 8),
                        SelectableText(Uri.parse(link).origin),
                      ],
                    ),
                  if (view['gameRules'] is String)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('查看玩法'),
                      children: [Text(view['gameRules'])],
                    ),
                  if (widget.networkHelp.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('网络帮助'),
                      children: widget.networkHelp,
                    ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => _run(widget.onClose),
                    child: const Text(
                      '关闭房间',
                      style: TextStyle(color: Color(0xffa33829)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 只在按钮上响应拖动，避免拦截游戏手势。相对位置在横竖屏切换后仍然有效。
class _MenuButton extends StatefulWidget {
  const _MenuButton({required this.onPressed, required this.highlight});
  final VoidCallback onPressed;
  final bool highlight;
  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<_MenuButton> {
  static const _size = 48.0;
  Alignment _position = const Alignment(1, -0.72);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: LayoutBuilder(
      builder: (context, bounds) {
        double move(double start, double delta, double length) =>
            length <= _size
            ? start
            : (start + 2 * delta / (length - _size)).clamp(-1.0, 1.0);
        return Align(
          alignment: _position,
          child: GestureDetector(
            onPanUpdate: (d) => setState(() {
              _position = Alignment(
                move(_position.x, d.delta.dx, bounds.maxWidth),
                move(_position.y, d.delta.dy, bounds.maxHeight),
              );
            }),
            onPanEnd: (_) => setState(() {
              _position = Alignment(_position.x < 0 ? -1 : 1, _position.y);
            }),
            child: Badge(
              isLabelVisible: widget.highlight,
              backgroundColor: const Color(0xffffc574),
              smallSize: 10,
              child: Material(
                elevation: 5,
                color: const Color(0xeb124d42),
                shape: const CircleBorder(
                  side: BorderSide(color: Colors.white70),
                ),
                child: IconButton(
                  tooltip: '平台菜单',
                  icon: const Icon(Icons.more_horiz, color: Colors.white),
                  onPressed: widget.onPressed,
                  constraints: const BoxConstraints.tightFor(
                    width: _size,
                    height: _size,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
