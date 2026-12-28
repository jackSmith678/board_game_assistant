import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_common/game_common.dart';
import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../application/host_controller.dart';
import '../infrastructure/lobby_server.dart';
import 'library_page.dart';
import 'match_board.dart';

const _green = Color(0xff124d42);
const _muted = Color(0xff45675d);
const _gold = Color(0xffffdf91);
const _red = Color(0xffa33829);
const _icons = {
  'leaf': '🌿',
  'sun': '☀️',
  'wave': '🌊',
  'star': '⭐',
  'moon': '🌙',
  'fire': '🔥',
};
const _heading = TextStyle(
  fontSize: 19,
  fontWeight: FontWeight.w700,
  color: _green,
);
const _caption = TextStyle(fontSize: 14, height: 1.5, color: _muted);
const _gap = SizedBox(height: 16);

class Home extends StatefulWidget {
  const Home({
    super.key,
    required this.check,
    required this.log,
    required this.protocol,
  });
  final Future<int> Function() check;
  final AppLogger log;
  final int protocol;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final host = HostController();
  HostMode mode = HostMode.player;
  int capacity = 6;
  final _options = <String, Object?>{};
  bool _loadingGames = true;
  bool _busy = false, _invalidBundle = false, _probing = false;
  int? _count;
  String? _permission;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run();
    _loadLibrary();
  }

  Future<void> _loadLibrary() async {
    setState(() => _loadingGames = true);
    await host.initialize();
    if (mounted) {
      setState(() {
        _loadingGames = false;
        _syncGame();
      });
    }
  }

  void _syncGame() {
    _options.clear();
    final game = host.library.current?.metadata;
    if (game != null) capacity = capacity.clamp(game.min, game.max);
  }

  Future<void> _library([InstallSource? source]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LibraryPage(library: host.library, source: source),
      ),
    );
    if (mounted) setState(_syncGame);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    host.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) host.refresh(health: true);
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    int? count;
    var invalidBundle = false;
    try {
      count = await widget.check();
    } on AppFailure catch (e) {
      invalidBundle = e.code == FailureCode.invalidBundle;
    } catch (_) {
      count = null;
    }
    if (!mounted) return;
    widget.log(
      count == null ? AppEvent.assetsUnavailable : AppEvent.assetsReady,
    );
    setState(() {
      _busy = false;
      _invalidBundle = invalidBundle;
      _count = count;
    });
  }

  Future<void> _probe({bool settings = false}) async {
    setState(() => _probing = true);
    final message = await host.permission(settings: settings);
    if (mounted) {
      setState(() {
        _probing = false;
        _permission = message;
      });
    }
  }

  Future<bool> _confirm(String title, String note, String action) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(note),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _act(VoidCallback action) {
    try {
      action();
    } on RoomError catch (e) {
      _notice(e.detail.$2);
    }
  }

  Future<void> _close() async {
    if (await _confirm('关闭房间？', '所有玩家都将断开连接，原来的二维码与加入凭证将失效。', '确认关闭') &&
        mounted) {
      await host.close();
    }
  }

  Future<void> _switch(LobbyServer server) async {
    final next = server.room.mode == HostMode.player
        ? HostMode.spectator
        : HostMode.player;
    if (await _confirm(
          '切换房主身份？',
          '切换后所有人需要重新准备。',
          next == HostMode.player ? '参与游戏' : '仅主持',
        ) &&
        mounted) {
      _act(() => server.changeMode(next));
    }
  }

  Widget _panel(List<Widget> children, {bool dark = false}) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: dark ? _green : Colors.white,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget _primary(String title, VoidCallback? action) => FilledButton(
    onPressed: action,
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 52),
      backgroundColor: _green,
      foregroundColor: Colors.white,
    ),
    child: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: host,
    builder: (context, _) {
      final server = host.server;
      final view = server?.room.hostSnapshot();
      final matchId = view?['matchId'];
      return PopScope(
        canPop: server == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && server != null) _close();
        },
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: SingleChildScrollView(
                  key: ValueKey((
                    server,
                    matchId,
                    view?['status'] == 'finished',
                  )),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.casino_rounded,
                            size: 34,
                            color: _green,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              '同桌',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 25,
                                color: _green,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                          if (server == null)
                            const Text('房主端', style: _caption)
                          else
                            TextButton(
                              onPressed: _close,
                              child: const Text(
                                '关闭房间',
                                style: TextStyle(color: _red),
                              ),
                            ),
                        ],
                      ),
                      _gap,
                      if (host.storageNotice != null) ...[
                        Text(host.storageNotice!, style: _caption),
                        _gap,
                      ],
                      if (host.problem != null) ...[
                        Semantics(
                          liveRegion: true,
                          child: Text(host.problem!, style: _caption),
                        ),
                        _gap,
                      ],
                      if (server == null)
                        ..._setup()
                      else if (matchId != null)
                        MatchBoard(
                          snapshot: view!,
                          gameHtml: server.gameHtml!,
                          me: server.room.hostPlayerId,
                          onPlay: (action) => _act(
                            () => server.hostPlay(
                              matchId,
                              view['phaseId'],
                              action,
                            ),
                          ),
                          onPause: () => _act(server.pause),
                          onResume: () => _act(server.resume),
                          onReturn: () => _act(server.returnToLobby),
                          onFinish: () async {
                            if (await _confirm(
                                  '结束本局？',
                                  '游戏将立即结算，房间会保留。',
                                  '确认结束',
                                ) &&
                                mounted &&
                                host.server == server &&
                                server.room.hostSnapshot()['matchId'] ==
                                    matchId) {
                              _act(server.finish);
                            }
                          },
                        )
                      else
                        ..._lobby(server),
                      _gap,
                      const Text(
                        '请在可信 Wi-Fi 或热点内使用。房主需保持应用在前台。无法互访时，请检查访客网络或 AP 隔离。',
                        style: _caption,
                      ),
                      if (Platform.isIOS) ...[
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: _probing ? null : () => _probe(),
                              child: Text(_probing ? '正在检查…' : '检查本地网络权限'),
                            ),
                            TextButton(
                              onPressed: _probing
                                  ? null
                                  : () => _probe(settings: true),
                              child: const Text('打开设置'),
                            ),
                          ],
                        ),
                        if (_permission != null)
                          Text(_permission!, style: _caption),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  List<Widget> _setup() {
    final game = host.library.current?.metadata;
    final ready = !host.busy && !_loadingGames && host.library.persistent;
    final enabled = ready && !_busy && _count != null && game != null;
    return [
      _panel([
        const Text(
          '开一桌',
          style: TextStyle(
            fontSize: 30,
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _loadingGames
              ? '正在加载游戏库…'
              : game == null
              ? (host.library.games.isEmpty
                    ? '还没有游戏，请先导入签名游戏包。'
                    : '所有游戏已停用，请在游戏库中启用。')
              : '${game.name}  ·  ${game.min} 至 ${game.max} 人  ·  扫码入座',
          style: const TextStyle(color: Color(0xffd3ebe3), height: 1.6),
        ),
        _gap,
        Row(
          children: [
            Icon(
              _count == null ? Icons.info_outline : Icons.offline_pin_rounded,
              color: _gold,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _busy
                    ? '正在检查玩家页面'
                    : _count == null
                    ? '无法读取玩家页面'
                    : '玩家页面已就绪',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            if (_count != null)
              Text('$_count 个文件', style: const TextStyle(color: _gold)),
          ],
        ),
        if (!_busy && _count == null)
          Text(
            _invalidBundle ? '安装包缺少完整的玩家页面。请重新构建并安装“同桌”。' : '读取失败，请重新检查。',
            style: const TextStyle(color: _gold),
          ),
      ], dark: true),
      _gap,
      if (_count == null)
        TextButton(
          onPressed: _busy || host.busy ? null : _run,
          child: const Text('重新检查'),
        ),
      _panel([
        const Text('我的游戏', style: _heading),
        if (game != null) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final g in host.library.games.where((g) => g.enabled))
                ChoiceChip(
                  label: Text(g.metadata.name),
                  selected: game.id == g.metadata.id,
                  onSelected: ready ? (_) => _selectGame(g.metadata.id) : null,
                ),
            ],
          ),
          Text('版本 ${game.version} · 约 ${game.minutes} 分钟', style: _caption),
        ],
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('导入 ZIP'),
              onPressed: ready ? () => _library(InstallSource.file) : null,
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.link),
              label: const Text('通过链接安装'),
              onPressed: ready ? () => _library(InstallSource.link) : null,
            ),
          ],
        ),
        TextButton.icon(
          icon: const Icon(Icons.auto_stories_outlined),
          label: const Text('游戏库与历史'),
          onPressed: ready ? () => _library() : null,
        ),
        if (!_loadingGames && !host.library.persistent)
          TextButton(onPressed: _loadLibrary, child: const Text('重试加载资料库')),
      ]),
      _gap,
      if (game != null) ...[
        _panel([
          const Text('我的身份', style: _heading),
          _gap,
          SegmentedButton<HostMode>(
            segments: const [
              ButtonSegment(value: HostMode.player, label: Text('参与游戏')),
              ButtonSegment(value: HostMode.spectator, label: Text('仅主持')),
            ],
            selected: {mode},
            onSelectionChanged: host.busy
                ? null
                : (value) => setState(() => mode = value.single),
          ),
          const SizedBox(height: 10),
          Text(
            mode == HostMode.player ? '你占一个玩家席位，也能管理房间。' : '你只管理房间，不占席位。',
            style: _caption,
          ),
          const Divider(height: 32),
          Row(
            children: [
              const Expanded(child: Text('席位上限', style: _heading)),
              IconButton(
                tooltip: '减少席位',
                onPressed: capacity > game.min && !host.busy
                    ? () => setState(() => capacity--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text('$capacity 人', style: _heading),
              IconButton(
                tooltip: '增加席位',
                onPressed: capacity < game.max && !host.busy
                    ? () => setState(() => capacity++)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ]),
        _gap,
      ],
      _primary(
        host.busy ? '正在创建…' : '创建房间',
        enabled ? () => host.create(mode, capacity) : null,
      ),
      if (_count != null)
        TextButton(
          onPressed: _busy || host.busy ? null : _run,
          child: const Text('检查玩家页面'),
        ),
      Text('等待大厅  ·  协议 v${widget.protocol}  ·  支持断线后自动恢复', style: _caption),
    ];
  }

  Future<void> _selectGame(String id) async {
    setState(() => _loadingGames = true);
    try {
      await host.library.select(id);
      _syncGame();
    } catch (_) {
      _notice('切换失败，请检查本地存储。');
    } finally {
      if (mounted) setState(() => _loadingGames = false);
    }
  }

  List<Widget> _lobby(LobbyServer server) {
    final game = host.library.current!.metadata;
    final room = server.room;
    final player = room.mode == HostMode.player;
    final seats = room.players;
    final local = seats
        .where((s) => s.playerId == room.hostPlayerId)
        .firstOrNull;
    final link = host.invitation;
    return [
      _panel([
        Row(
          children: [
            Expanded(
              child: Text(
                '房间  ${room.code}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              room.locked ? '已锁定' : '可加入',
              style: const TextStyle(color: _gold),
            ),
          ],
        ),
        if (link != null) ...[
          _gap,
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: QrImageView(
                data: link,
                size: 184,
                padding: const EdgeInsets.all(13),
                backgroundColor: Colors.white,
                semanticsLabel: '扫码加入当前房间',
              ),
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            host.base!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          const SizedBox(height: 6),
          const Text(
            '打开上方地址，输入下方 6 位加入凭证',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xffd3ebe3), fontSize: 13),
          ),
          SelectableText(
            host.pin!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _gold,
              fontFamily: 'monospace',
              letterSpacing: 4,
              fontWeight: FontWeight.bold,
              fontSize: 26,
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              _notice('已复制完整邀请链接，请仅分享给本桌玩家。');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('复制邀请链接'),
          ),
        ] else
          const Text('暂无可用地址，请连接局域网。', style: TextStyle(color: _gold)),
      ], dark: true),
      if (host.addresses.length > 1)
        Wrap(
          spacing: 6,
          children: [
            for (final ip in host.addresses)
              ChoiceChip(
                label: Text(ip),
                selected: host.selected == ip,
                onSelected: (_) => host.select(ip),
              ),
          ],
        ),
      if (server.port != 8080)
        Text('8080 不可用，已切换到端口 ${server.port}。', style: _caption),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: () => host.refresh(health: true),
            icon: const Icon(Icons.refresh),
            label: const Text('刷新地址'),
          ),
          TextButton.icon(
            onPressed: () => _act(() => server.lock(!room.locked)),
            icon: Icon(room.locked ? Icons.lock_open : Icons.lock_outline),
            label: Text(room.locked ? '解锁房间' : '锁定房间'),
          ),
        ],
      ),
      _panel([
        Text('等待大厅   ${seats.length} / ${room.capacity}', style: _heading),
        if (seats.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('还没有人入座，邀请朋友扫码吧。', style: _caption),
          ),
        for (final seat in seats) ...[
          const Divider(height: 20),
          Row(
            children: [
              Text(
                _icons[seat.avatarId]!,
                style: const TextStyle(fontSize: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${seat.seatIndex + 1}  ${seat.nickname}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      !seat.connected
                          ? '离线 · 保留席位'
                          : seat.isReady
                          ? '已准备'
                          : '未准备',
                      style: TextStyle(
                        color: seat.isReady && seat.connected ? _green : _muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (seat == local)
                const Text('我', style: _caption)
              else
                TextButton(
                  onPressed: () async {
                    if (await _confirm(
                          '移除此玩家？',
                          '将让“${seat.nickname}”离开大厅，原会话立即失效。',
                          '确认移除',
                        ) &&
                        mounted) {
                      _act(() => server.kick(seat.playerId));
                    }
                  },
                  child: const Text('移除', style: TextStyle(color: _red)),
                ),
            ],
          ),
        ],
        if (local != null) ...[
          _gap,
          _primary(
            local.isReady ? '取消准备' : '准备',
            () => _act(() => server.hostReady(!local.isReady)),
          ),
        ],
        TextButton(
          onPressed: () => _switch(server),
          child: Text(player ? '切换为仅主持' : '切换为参与游戏'),
        ),
      ]),
      _gap,
      _panel([
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(game.name, style: _heading),
                  Text(
                    '${game.min} 至 ${game.max} 人 · ${game.category}',
                    style: _caption,
                  ),
                ],
              ),
            ),
            const Icon(Icons.extension_outlined, size: 48, color: _green),
          ],
        ),
        _gap,
        Text(game.rules, style: _caption),
        _gap,
        for (final option in game.options.entries) ...[
          Text(option.value.label, style: _heading),
          Wrap(
            spacing: 8,
            children: [
              for (final item in option.value.choices.entries)
                ChoiceChip(
                  label: Text(item.value),
                  selected:
                      (_options[option.key] ?? game.defaults[option.key]) ==
                      item.key,
                  onSelected: (_) =>
                      setState(() => _options[option.key] = item.key),
                ),
            ],
          ),
          _gap,
        ],
        _primary(
          '开始游戏',
          room.canStart
              ? () => _act(() => server.startGame(options: _options))
              : null,
        ),
        const SizedBox(height: 8),
        Text(
          room.canStart
              ? '全部就绪，开局后将锁定本局名单。'
              : room.capacity < game.min
              ? '本房间席位不足，请重新创建至少 ${game.min} 席的房间。'
              : '至少 ${game.min} 人入座，所有人在线并准备后即可开始。',
          style: _caption,
        ),
      ]),
    ];
  }
}
