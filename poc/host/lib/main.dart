import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'addresses.dart';
import 'bundle.dart';
import 'lan_server.dart';

void main() => runApp(const MainApp());

const _ink = Color(0xff143c35);
const _green = Color(0xff14594e);
const _paper = Color(0xfff5f4ed);
const _device = MethodChannel('lan_poc/device');

class MainApp extends StatelessWidget {
  const MainApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '同桌联机测试',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _green, primary: _green),
      scaffoldBackgroundColor: _paper,
    ),
    home: const Dashboard(),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  LanServer? _server;
  Timer? _watch;
  List<String> _ips = [];
  String? _selected;
  bool _busy = false, _conflict = false, _checking = false, _polling = false;
  String? _problem;
  String _permission = '点按检查以测试本地网络权限。单独启动服务可能不会弹窗。';
  final _logs = <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watch?.cancel();
    unawaited(_server?.stop());
    if (_server != null) unawaited(_awake(false));
    super.dispose();
  }

  void _record(String event) {
    if (!mounted) return;
    final time = DateTime.now().toIso8601String().substring(11, 19);
    setState(() {
      _logs.insert(0, '$time  $event');
      if (_logs.length > 50) _logs.removeLast();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_server == null) return;
    _record('应用状态 · ${state.name}');
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
      unawaited(_checkHealth());
    }
  }

  Future<void> _checkHealth() async {
    final server = _server;
    if (server == null) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2)
      ..findProxy = (_) => 'DIRECT';
    try {
      final uri = Uri.parse('http://127.0.0.1:${server.port}/api/health');
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      await response.drain<void>();
      if (response.statusCode != 200) throw const HttpException('health');
      if (mounted && server == _server) {
        _problem = null;
        _record('本机服务响应正常，请在另一台手机确认');
      }
    } catch (_) {
      if (mounted && server == _server) {
        _problem = '本机健康检查失败，请停止后重新启动。';
        _record(_problem!);
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _refresh() async {
    final server = _server;
    if (server == null || _polling) return;
    _polling = true;
    try {
      final ips = await localAddresses();
      if (!mounted || _server != server || listEquals(_ips, ips)) return;
      server.addresses = ips;
      _ips = ips;
      if (!ips.contains(_selected)) _selected = ips.firstOrNull;
      _record(ips.isEmpty ? '未找到可用局域网地址' : '地址已更新，请重新扫码');
    } on SocketException {
      if (mounted && _server == server && _ips.isNotEmpty) {
        _ips = server.addresses = [];
        _selected = null;
        _record('读取网络接口失败');
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _awake(bool awake) async {
    try {
      await _device.invokeMethod<void>('awake', awake);
    } on PlatformException {
      _record('请手动保持屏幕常亮');
    } on MissingPluginException {
      _record('请手动保持屏幕常亮');
    }
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    ServerSocket? blocker;
    LanServer? next;
    try {
      next = LanServer(await loadWebFiles(), onEvent: _record);
      if (_conflict) {
        try {
          blocker = await ServerSocket.bind(InternetAddress.anyIPv4, 8080);
        } on SocketException {
          _record('8080 已被其他服务占用');
        }
      }
      await next.start();
      if (!mounted) {
        await next.stop();
        return;
      }
      _server = next;
      _record('HTTP 与 WebSocket 已启动 · ${next.port}');
      await _awake(true);
      await _refresh();
      if (mounted) {
        _watch = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
        await _checkHealth();
      }
    } catch (e) {
      _watch?.cancel();
      await next?.stop();
      await _awake(false);
      _server = null;
      _problem = e is SocketException
          ? '端口绑定失败，请检查网络或稍后重试。'
          : '启动失败，请确认已构建并打包测试页面。';
      _record('$_problem (${e.runtimeType})');
    } finally {
      await blocker?.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    setState(() => _busy = true);
    _watch?.cancel();
    final server = _server;
    _server = null;
    try {
      await server?.stop();
      _record('服务已停止，连接已释放');
      _problem = null;
    } catch (_) {
      _problem = '关闭服务时出现异常，请检查端口能否重新绑定。';
      _record(_problem!);
    } finally {
      await _awake(false);
      if (mounted) {
        setState(() {
          _selected = null;
          _ips = [];
          _busy = false;
        });
      }
    }
  }

  Future<void> _probe() async {
    setState(() => _checking = true);
    String? result;
    try {
      result = await _device.invokeMethod<String>('probe');
    } on PlatformException {
      result = 'unknown';
    }
    if (!mounted) return;
    _permission = switch (result) {
      'ready' => '本地网络探测已就绪，请在另一台手机打开测试页确认。',
      'denied' => '本地网络访问受限。请前往设置允许“本地网络”，返回后重新检查。',
      _ => '未能确定权限。请检查 Wi-Fi 和系统设置，返回后重试。',
    };
    _checking = false;
    _record(_permission);
  }

  @override
  Widget build(BuildContext context) {
    final server = _server;
    final running = server != null;
    final url = _selected == null || server == null
        ? null
        : 'http://$_selected:${server.port}';
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.casino_rounded, color: _green, size: 34),
                      SizedBox(width: 8),
                      Text(
                        '同桌',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Spacer(),
                      Text('房主端  /  连接测试', style: TextStyle(color: _green)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _Panel(
                    children: [
                      Text(
                        running ? '服务运行中' : '局域网测试',
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (server != null)
                        Wrap(
                          spacing: 16,
                          children: [
                            Text('监听端口 ${server.port}'),
                            Text('浏览器连接 ${server.clients}'),
                          ],
                        )
                      else
                        const Text('在可信 Wi-Fi 或热点中启动服务，另一台手机用浏览器访问。测试时请保持前台。'),
                      if (_problem != null)
                        Text(
                          _problem!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      if (!running)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          value: _conflict,
                          title: const Text(
                            '占用 8080 测试备用端口',
                            style: TextStyle(fontSize: 14),
                          ),
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _conflict = value),
                        ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _busy ? null : (running ? _stop : _start),
                        icon: Icon(
                          running
                              ? Icons.stop_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(
                          _busy
                              ? '处理中…'
                              : running
                              ? '停止服务'
                              : '启动服务',
                        ),
                      ),
                      if (url != null) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: QrImageView(
                            data: url,
                            size: 184,
                            backgroundColor: Colors.white,
                          ),
                        ),
                        Center(
                          child: SelectableText(
                            url,
                            style: const TextStyle(
                              color: _green,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_ips.length > 1)
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final ip in _ips)
                                ChoiceChip(
                                  label: Text(ip),
                                  selected: _selected == ip,
                                  onSelected: (_) =>
                                      setState(() => _selected = ip),
                                ),
                            ],
                          ),
                      ] else if (running)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text('没有可用的局域网 IPv4 地址。请连接 Wi-Fi 或开启热点。'),
                        ),
                      if (running)
                        TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _refresh();
                                  await _checkHealth();
                                },
                          icon: const Icon(Icons.refresh),
                          label: const Text('刷新地址并检查服务'),
                        ),
                    ],
                  ),
                  if (Platform.isIOS)
                    _Panel(
                      children: [
                        const _Heading('iPhone 本地网络'),
                        Text(_permission),
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: _checking ? null : _probe,
                              child: Text(_checking ? '正在检查…' : '检查权限'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _device.invokeMethod<void>('settings'),
                              child: const Text('打开设置'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  _Panel(
                    children: [
                      Row(
                        children: [
                          const Expanded(child: _Heading('测试记录')),
                          TextButton(
                            onPressed: _logs.isEmpty
                                ? null
                                : () async {
                                    await Clipboard.setData(
                                      ClipboardData(
                                        text: _logs.reversed.join('\n'),
                                      ),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text('已复制测试记录'),
                                            ),
                                          );
                                    }
                                  },
                            child: const Text('复制记录'),
                          ),
                        ],
                      ),
                      if (_logs.isEmpty)
                        const Text('启动后，在另一台手机上发送测试消息，核对两端的编号。'),
                      for (final log in _logs.take(8))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(log),
                        ),
                    ],
                  ),
                  const Text(
                    '无法连接时，请确认两台手机在同一网络，检查访客网络或 AP 隔离。切换网络后重新扫码。仅在可信局域网中使用，测试结束后请停止服务。',
                    style: TextStyle(color: Color(0xff52625c), height: 1.5),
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

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: _ink,
      ),
    ),
  );
}
