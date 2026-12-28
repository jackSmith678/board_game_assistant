import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';

import '../infrastructure/game_package.dart';
import '../infrastructure/local_library.dart';

enum InstallSource { file, link }

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.library, this.source});
  final InstallSource? source;
  final LocalLibrary library;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  LocalLibrary get lib => widget.library;
  bool busy = false;
  List<Map<String, Object?>> records = [];
  @override
  void initState() {
    super.initState();
    if (lib.persistent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _run(() async {
          records = await lib.history();
          if (!mounted) return;
          if (widget.source == InstallSource.file) await _zip();
          if (widget.source == InstallSource.link) await _url();
        });
      });
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } on FormatException catch (e) {
      _notice(e.message);
    } catch (_) {
      _notice('操作失败，请检查文件、授权或剩余空间。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('请确认操作'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> _install(GamePackage game) async {
    final m = game.metadata;
    if (!mounted ||
        !await _confirm(
          '安装《${m.name}》 ${m.version}？\n${m.source} · ${m.min} 至 ${m.max} 人\n\n${m.rules}\n\n签名已验证。游戏会在本机运行脚本，请仅安装信任的内容。',
        )) {
      return;
    }
    await lib.installGame(game);
    _notice('已安装并选中《${m.name}》，返回首页即可建房。');
  }

  Future<void> _zip() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (file == null) return;
    if (await file.length() > GamePackage.maxBytes) {
      throw const FormatException('游戏包超过 2 MiB');
    }
    await _install(await GamePackage.decode(await file.readAsBytes()));
  }

  Future<void> _url() async {
    var value = '';
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('通过链接安装'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(labelText: 'HTTPS 游戏包直链'),
          onChanged: (v) => value = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, value),
            child: const Text('下载并校验'),
          ),
        ],
      ),
    );
    if (link != null) await _install(await GamePackage.download(link));
  }

  Future<void> _read() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null || !mounted) return;
    if (await file.length() > 1024 * 1024) {
      throw const FormatException('文件超过 1 MiB');
    }
    final String raw;
    try {
      raw = utf8.decode(await file.readAsBytes());
    } on FormatException {
      throw const FormatException('请使用 UTF-8 编码的 JSON 文件');
    }
    if (!mounted) return;
    if (!await _confirm('恢复已安装游戏的开关和选择？历史记录会保留。')) return;
    await lib.restore(raw);
    _notice('已保存，下一次建房时生效。');
  }

  Future<void> _save(String raw, String name) async {
    final file = await FilePicker.saveFile(
      fileName: '$name.json',
      bytes: Uint8List.fromList(utf8.encode(raw)),
      mimeType: 'application/json',
    );
    if (file != null) _notice('文件已保存。');
  }

  Widget _button(String text, Future<void> Function() task) => TextButton(
    onPressed: busy || !lib.persistent ? null : () => _run(task),
    child: Text(text),
  );
  Widget _entry(RegisteredGame game) {
    final m = game.metadata;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    m.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(game.enabled ? '已启用' : '已停用'),
                Switch(
                  value: game.enabled,
                  onChanged: busy
                      ? null
                      : (value) => _run(() => lib.enable(m.id, value)),
                ),
              ],
            ),
            Text('${m.category} · ${m.min} 至 ${m.max} 人 · 约 ${m.minutes} 分钟'),
            const SizedBox(height: 12),
            Text(m.rules, style: const TextStyle(height: 1.6)),
            const Divider(height: 26),
            Text('独立游戏包 · ${m.version}'),
            Text('来源  ${m.source}'),
            Text(
              [
                ...m.modes.map((it) => it.name == 'player' ? '房主参与' : '仅主持'),
                if (m.reconnect) '断线恢复',
              ].join(' · '),
            ),

            Wrap(
              children: [
                if (lib.canRollback(m.id))
                  _button('切换上一版', () async {
                    if (await _confirm('切换《${m.name}》至上一版？')) {
                      await lib.rollbackGame(m.id);
                    }
                  }),
                _button('卸载游戏包', () async {
                  if (await _confirm('卸载《${m.name}》及其保留版本？匿名历史将保留。')) {
                    await lib.removeGame(m.id);
                  }
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _history(Map<String, Object?> row) {
    final m = lib.games
        .where((g) => g.metadata.id == row['game_id'])
        .firstOrNull
        ?.metadata;
    final time = DateTime.fromMillisecondsSinceEpoch(row['ended_at'] as int)
        .toString()
        .substring(0, 16);
    return ListTile(
      title: Text('${m?.name ?? row['game_id']} · 对局结束'),
      subtitle: Text(
        '$time  ·  ${row['seats']} 人  ·  ${row['host_mode'] == 'player' ? '参与' : '仅主持'}\n规则 ${row['game_version']} · 内容 ${row['content_version']}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('游戏与资料库')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 40),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (!lib.persistent) const Text('资料库暂不可用，请返回首页重试。'),
            Text('安装游戏包', style: Theme.of(context).textTheme.titleLarge),
            const Text('支持已签名的 ZIP，最大 2 MiB。安装后可以离线游玩。'),
            Wrap(children: [_button('导入 ZIP', _zip), _button('通过链接安装', _url)]),
            for (final game in lib.games) _entry(game),
            const SizedBox(height: 20),
            Text('备份与恢复', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('备份只包含游戏选择和启用状态。恢复前请先安装对应的签名 ZIP。游戏包、历史和玩家信息不在备份中。'),
            Wrap(
              children: [
                _button('备份到文件', () => _save(lib.backup(), 'tongzhuo-backup')),
                _button('从文件恢复', () => _read()),
              ],
            ),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '最近对局',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (records.isNotEmpty)
                  _button('清除全部历史', () async {
                    if (!await _confirm('删除所有对局摘要？清除后无法恢复。')) return;
                    await lib.clearHistory();
                    records = [];
                  }),
              ],
            ),
            if (records.isEmpty)
              const Text('暂无历史。房间运行时请保持应用在前台，关闭进程后无法续局。')
            else ...[
              const Text('显示最近 100 局。历史不记录昵称和游戏内容。'),
              for (final row in records) _history(row),
            ],
          ],
        ),
      ),
    ),
  );
}
