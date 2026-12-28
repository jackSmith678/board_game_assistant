import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:game_common/game_common.dart';
import 'package:game_models/game_models.dart';

import '../domain/room_coordinator.dart';
import '../infrastructure/asset_web_host.dart';
import '../infrastructure/lobby_server.dart';
import '../infrastructure/local_library.dart';
import '../infrastructure/network_addresses.dart';

const _device = MethodChannel('host_app/device');
Future<void> _awake(bool value) async {
  try {
    await _device.invokeMethod<void>('awake', value);
  } on PlatformException {
    return;
  } on MissingPluginException {
    return;
  }
}

Future<AssetWebHost> _load() => AssetWebHost.load(rootBundle);

class HostController extends ChangeNotifier {
  HostController({
    this.lookup = localAddresses,
    this.awake = _awake,
    this.load = _load,
  });
  final Future<List<String>> Function() lookup;
  final Future<void> Function(bool) awake;
  final Future<AssetWebHost> Function() load;
  LobbyServer? server;
  LocalLibrary library = LocalLibrary.unavailable();
  String? storageNotice;
  String? _lastSaved;
  int _created = 0, _started = 0;
  String _historyRoom = '';
  Future<void> _saving = Future.value();

  Future<void> initialize() async {
    try {
      final opened = await LocalLibrary.open();
      if (_disposed) {
        await opened.close();
        return;
      }
      storageNotice = null;
      library = opened;
      if (opened.damagedPackages) storageNotice = '部分游戏包无法加载，已跳过这些版本。请重新导入。';
    } on FormatException catch (e) {
      storageNotice = '${e.message}。请重试后再导入游戏。';
    } catch (_) {
      storageNotice = '资料库不可用。请重试后再导入游戏。';
    }
    _notify();
  }

  void _roomChanged() {
    if (_disposed) return;
    final room = server?.room;
    if (room != null && library.persistent) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (room.status == RoomStatus.waiting) {
        _started = 0;
      } else if (room.status == RoomStatus.playing && _started == 0) {
        _started = now;
      } else if (room.status == RoomStatus.finished) {
        final snap = room.hostSnapshot();
        final match = snap['matchId'] as String;
        if (_lastSaved != match) {
          _lastSaved = match;
          final roomKey = _historyRoom, created = _created, started = _started;
          _saving = _saving
              .then((_) => library.record(snap, roomKey, created, started, now))
              .catchError((Object _) {
                storageNotice = '本局历史未保存，结算结果仍然有效。请检查可用空间。';
                _notify();
              });
        }
      }
    }
    _notify();
  }

  Timer? _monitor;
  bool _disposed = false, _refreshing = false;
  bool busy = false;
  String? problem;
  String? _key, _pin, selected;
  List<String> addresses = const [];
  String? get base => server == null || selected == null
      ? null
      : 'http://$selected:${server!.port}';
  String? get invitation => base == null ? null : '$base/#join=$_key';
  String? get pin => _pin;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> create(HostMode mode, int capacity) async {
    if (busy || server != null || _disposed) return;
    busy = true;
    problem = null;
    _notify();
    LobbyServer? next;
    try {
      final game = library.current;
      final package = library.currentGame;
      if (game == null || package == null) {
        problem = '请先导入并启用游戏包。';
        return;
      }
      if (package.certificateExpired) {
        problem = '当前游戏版本已过期，请安装更新的游戏包。';
        return;
      }
      if (capacity < game.metadata.min || capacity > game.metadata.max) {
        problem = '席位数超出游戏支持的范围。';
        return;
      }
      final ips = await lookup();
      if (ips.isEmpty) {
        problem = '没有可用的局域网地址。请连接 Wi-Fi 或开启个人热点后重试。';
        return;
      }
      final web = await load();
      if (_disposed) return;
      final key = secureId();
      final pin = sixDigits();
      next = LobbyServer(
        RoomCoordinator(
          mode: mode,
          capacity: capacity,
          game: game,
          invitation: key,
          pin: pin,
        ),
        web,
        onChanged: _roomChanged,
        gameHtml: package.html,
      );
      await next.start(ips);
      if (_disposed) {
        await next.stop();
        return;
      }
      _created = DateTime.now().millisecondsSinceEpoch;
      _historyRoom = secureId();
      _started = 0;
      server = next;
      _key = key;
      _pin = pin;
      addresses = ips;
      selected = ips.first;
      await awake(true);
      if (_disposed) {
        await awake(false);
        return;
      }
      _monitor = Timer.periodic(const Duration(seconds: 3), (_) => refresh());
    } catch (error) {
      await next?.stop();
      server = null;
      _key = _pin = null;
      selected = null;
      problem = error is AppFailure
          ? '玩家页面不可用，请重新构建并安装。'
          : '服务启动失败，请检查网络、权限和端口后重试。';
    } finally {
      busy = false;
      _notify();
    }
  }

  void select(String ip) {
    if (addresses.contains(ip)) {
      selected = ip;
      _notify();
    }
  }

  Future<void> refresh({bool health = false}) async {
    final active = server;
    if (active == null || _refreshing || busy) return;
    _refreshing = true;
    try {
      List<String> ips;
      try {
        ips = await lookup();
      } on SocketException {
        ips = [];
      }
      if (_disposed || server != active || busy) return;
      if (!listEquals(ips, addresses)) {
        active.addresses = addresses = ips;
        if (!ips.contains(selected)) selected = ips.firstOrNull;
        problem = ips.isEmpty ? '网络已断开。连接 Wi-Fi 或热点后刷新地址。' : '地址已更新，请让玩家重新扫码。';
        _notify();
      }
      if (health) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 2)
          ..findProxy = (_) => 'DIRECT';
        try {
          final request = await client.getUrl(
            Uri.parse('http://127.0.0.1:${active.port}/api/health'),
          );
          final response = await request.close().timeout(
            const Duration(seconds: 2),
          );
          await response.drain<void>();
          if (response.statusCode != 200) throw const HttpException('health');
          if (server == active && ips.isNotEmpty) {
            problem = '本机服务正常。切换网络后，请用新地址重新扫码。';
          }
        } catch (_) {
          if (server == active) problem = '服务无响应，请关闭房间后重新创建。';
        } finally {
          client.close(force: true);
          _notify();
        }
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> close() async {
    if (busy || server == null) return;
    busy = true;
    _monitor?.cancel();
    final old = server!;
    _key = _pin = null;
    selected = null;
    server = null;
    addresses = const [];
    problem = null;
    _notify();
    try {
      await old.stop();
      await _saving;
      try {
        await library.endRoom(_historyRoom);
      } catch (_) {
        storageNotice = '未能更新本地房间记录。';
      }
    } finally {
      await awake(false);
      busy = false;
      _notify();
    }
  }

  Future<String> permission({bool settings = false}) async {
    try {
      if (settings) {
        await _device.invokeMethod<void>('settings');
        return '请允许“本地网络”，返回后再次检查。';
      }
      final value = await _device.invokeMethod<String>('probe');
      return switch (value) {
        'ready' => '本地网络探测就绪，请让另一台手机扫码确认。',
        'denied' => '访问受限，请在设置中允许“本地网络”。',
        _ => '权限尚未确定，请检查 Wi-Fi 和系统设置。',
      };
    } on PlatformException {
      return '请前往系统设置检查本地网络权限。';
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _monitor?.cancel();
    if (server != null) {
      unawaited(server!.stop());
      unawaited(awake(false));
    }
    unawaited(_saving.then((_) => library.close()));
    super.dispose();
  }
}
