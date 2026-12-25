import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../infrastructure/wire.dart';

Play? readGameAction(String raw, Fields view) {
  if (view['status'] != 'playing' ||
      view['hostMode'] != 'player' ||
      raw.length > maxClientBytes) {
    return null;
  }
  try {
    final map = decodeObject(raw);
    final type = map['type'], params = map['params'];
    if (map.length != 5 ||
        map['kind'] != 'play' ||
        map['matchId'] != view['matchId'] ||
        map['phaseId'] != view['phaseId'] ||
        type is! String ||
        !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,47}$').hasMatch(type) ||
        params is! Json ||
        params.keys.any(
          const {
            'playerId',
            'actorId',
            'role',
            'seatIndex',
            'isHost',
            'permissions',
            'hostId',
          }.contains,
        ) ||
        utf8.encode(jsonEncode(params)).length > 8192) {
      return null;
    }
    return Play(type, params);
  } catch (_) {
    return null;
  }
}

Fields gameSnapshot(Fields view, String? me) => {
  'kind': 'snapshot',
  'me': me,
  'pending': false,
  'serverOffsetMs': 0,
  for (final key in [
    'matchId',
    'phaseId',
    'phase',
    'status',
    'deadline',
    'remainingMs',
    'players',
    'publicState',
    'result',
    'departedIds',
  ])
    key: view[key],
  'privateState': me == null ? null : view['privateState'],
};

class PackageBoard extends StatefulWidget {
  const PackageBoard({
    super.key,
    required this.html,
    required this.snapshot,
    required this.me,
    required this.onPlay,
  });
  final String html;
  final Fields snapshot;
  final String? me;
  final ValueChanged<Play> onPlay;
  @override
  State<PackageBoard> createState() => _PackageBoardState();
}

class _PackageBoardState extends State<PackageBoard>
    with WidgetsBindingObserver {
  static const _policy =
      '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'unsafe-inline\'; style-src \'unsafe-inline\'; img-src data:; font-src data:; base-uri \'none\'; form-action \'none\'">';
  final _rate = RateWindow(10, const Duration(seconds: 1));
  WebViewController? _controller;
  bool _ready = false, _failed = false, _hidden = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeJavaScriptChannel('GameBridge');
    _controller = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _hidden = state != AppLifecycleState.resumed);
  }

  void _fail() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  Future<void> _load() async {
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) =>
              !_ready &&
                  (req.url == 'about:blank' ||
                      req.url.startsWith('data:text/html'))
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) {
            if (!mounted || controller != _controller) return;
            setState(() => _ready = true);
            _send();
          },
        ),
      );
      await controller.addJavaScriptChannel(
        'GameBridge',
        onMessageReceived: (msg) {
          if (!mounted ||
              !_ready ||
              _hidden ||
              controller != _controller ||
              widget.me == null ||
              _rate.exhausted) {
            return;
          }
          _rate.take();
          final play = readGameAction(msg.message, widget.snapshot);
          if (play != null) widget.onPlay(play);
        },
      );
      if (!mounted) return;
      setState(() => _controller = controller);
      await controller.loadHtmlString('$_policy${widget.html}');
    } catch (_) {
      _fail();
    }
  }

  @override
  void didUpdateWidget(PackageBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready) _send();
  }

  Future<void> _send() async {
    final json = jsonEncode(
      jsonEncode(gameSnapshot(widget.snapshot, widget.me)),
    );
    try {
      await _controller?.runJavaScript(
        "window.dispatchEvent(new MessageEvent('message',{data:JSON.parse($json)}));void 0;",
      );
    } catch (_) {
      _fail();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const Text('游戏界面未能加载，请结束本局后重试。');
    return SizedBox(
      height: 380,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_controller != null) WebViewWidget(controller: _controller!),
            if (!_ready) const Center(child: CircularProgressIndicator()),
            if (_hidden) const ColoredBox(color: Colors.white),
          ],
        ),
      ),
    );
  }
}
