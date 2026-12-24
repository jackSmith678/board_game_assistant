import 'package:flutter/material.dart';
import 'package:game_common/game_common.dart';

const _green = Color(0xff124d42);
const _cream = Color(0xfffffdf3);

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

class _HomeState extends State<Home> {
  bool _busy = false;
  bool _invalidBundle = false;
  int? _count;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    int? count;
    var invalidBundle = false;
    try {
      count = await widget.check();
    } on AppFailure catch (error) {
      invalidBundle = error.code == FailureCode.invalidBundle;
    } catch (_) {
      // Never expose file paths or raw exception text in the UI or diagnostics.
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

  @override
  Widget build(BuildContext context) {
    final failed = !_busy && _count == null;
    final title = _busy
        ? '正在检查玩家页面'
        : failed
        ? '无法读取玩家页面'
        : '玩家页面已就绪';
    final detail = _busy
        ? '正在读取本机资源…'
        : _invalidBundle
        ? '安装包缺少完整的玩家页面。请重新构建并安装“同桌”。'
        : failed
        ? '请重新检查。如果仍然失败，请安装包含完整网页资源的版本。'
        : '已从本机读取 $_count 个文件，无需访问互联网。';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
              children: [
                Row(
                  children: [
                    const Icon(Icons.casino_rounded, size: 36, color: _green),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '同桌',
                        style: TextStyle(
                          fontSize: 25,
                          color: _green,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: const Color(0xffb5cfc5)),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Text(
                          '房主端',
                          style: TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: _green,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _busy
                              ? const CircularProgressIndicator(color: _cream)
                              : Icon(
                                  failed
                                      ? Icons.warning_amber_rounded
                                      : Icons.offline_pin_rounded,
                                  size: 48,
                                  color: const Color(0xffffdf91),
                                ),
                        ),
                        const SizedBox(height: 26),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            title,
                            style: const TextStyle(
                              color: _cream,
                              fontSize: 25,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          detail,
                          style: const TextStyle(
                            color: Color(0xffd3ebe3),
                            height: 1.55,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: _busy ? null : _run,
                          style: FilledButton.styleFrom(
                            backgroundColor: _cream,
                            foregroundColor: _green,
                            minimumSize: const Size(0, 52),
                          ),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(failed ? '重新检查' : '检查玩家页面'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  '离线检查',
                  style: TextStyle(
                    color: _green,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '关闭 Wi-Fi 和移动数据，再点上方按钮。页面仍显示已就绪，就说明应用能直接读取内置文件。',
                  style: TextStyle(
                    color: Color(0xff44685f),
                    height: 1.65,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(color: Color(0xffcedbd2)),
                const SizedBox(height: 10),
                Text(
                  '协议 v${widget.protocol}   ·   尚未开放房间功能',
                  style: const TextStyle(color: Color(0xff50736b)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
