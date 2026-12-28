import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:game_models/game_models.dart';
import 'package:game_runtime/game_runtime.dart';
import 'package:yaml/yaml.dart';

const _reference = 'docs/game_sdk.md';
const _guide = 'docs/game.md';
const _packages = ['game_models', 'game_core', 'game_runtime'];
const _templates = ['sun_moon', 'relay', 'quiz', 'undercover'];

// Only export files the standalone packager needs. In particular, never walk
// an author's game directory, which may contain local files or credentials.
final _sources = [
  'tool/package_game.dart',
  for (final name in _packages) ...[
    'packages/$name/pubspec.yaml',
    'packages/$name/lib/$name.dart',
  ],
  'packages/game_core/lib/src/contracts.dart',
  'packages/game_core/lib/src/registry.dart',
  'packages/game_core/lib/src/coordinator.dart',
  'packages/game_runtime/lib/src/manifest.dart',
  'packages/game_runtime/lib/src/developer_certificate.dart',
  'packages/game_runtime/lib/src/script_game.dart',
  for (final game in _templates)
    for (final file in GameManifest.files) 'games/$game/$file',
];

String _pubspec() {
  final root = loadYaml(File('pubspec.yaml').readAsStringSync());
  final locked = loadYaml(File('pubspec.lock').readAsStringSync())['packages'];
  return '''
name: tongzhuo_game_sdk
publish_to: none
environment:
  sdk: ${root['environment']['sdk']}
workspace:
${_packages.map((name) => '  - packages/$name').join('\n')}
dependencies:
  archive: ${locked['archive']['version']}
  cryptography: ${locked['cryptography']['version']}
  game_runtime: ${root['dev_dependencies']['game_runtime']}
''';
}

String _render(String source, String version) {
  const start = '<!-- sdk:begin -->', end = '<!-- sdk:end -->';
  final a = source.indexOf(start), b = source.indexOf(end);
  if (a < 0 || b <= a) throw FormatException('缺少 SDK 自动生成区间', _reference);
  final rows = GameManifest.limits.entries.map((entry) {
    final bytes = entry.value;
    final size = bytes % 1024 == 0 ? '${bytes ~/ 1024} KiB' : '$bytes 字节';
    final limit = entry.key == GameManifest.signature ? '固定' : '最多';
    return '| `${entry.key}` | $limit $size |';
  });
  return source.replaceRange(a + start.length, b, '''

清单中的 `sdkVersion` 固定为 `"$version"`。房主模式为 ${HostMode.values.map((m) => '`${m.name}`').join(' 和 ')}。

| 游戏 ZIP 中的路径 | 解压后大小 |
|---|---|
${rows.join('\n')}

''');
}

void main(List<String> args) {
  final check = args.length == 1 && args.first == '--check';
  if (args.isNotEmpty && !check) {
    stderr.writeln('dart run tool/generate_game_sdk.dart [--check]');
    exitCode = 64;
    return;
  }
  final archive = Archive();
  for (final path in _sources) {
    archive.add(ArchiveFile.bytes(path, File(path).readAsBytesSync()));
  }
  final versions = <String>{};
  for (final game in _templates) {
    final file = archive.findFile('games/$game/manifest.json')!;
    final manifest = jsonDecode(utf8.decode(file.content));
    GameManifest.parse(manifest);
    versions.add(manifest['sdkVersion'] as String);
  }
  final version = versions.single;
  final file = File(_reference);
  final original = file.readAsStringSync();
  final rendered = _render(original, version);
  const marker = '<!-- sdk:contract -->';
  final template = File('tool/game.md.in').readAsStringSync();
  final start = rendered.indexOf('## 2 游戏包格式');
  if (start < 0 || template.split(marker).length != 2) {
    throw const FormatException('请检查 SDK 接口章节与游戏指南占位符');
  }
  final guide =
      '<!-- 由 tool/generate_game_sdk.dart 生成，请勿直接修改 -->\n'
      '${template.replaceFirst(marker, rendered.substring(start).trimRight())}';
  final output = File(_guide);
  archive.add(ArchiveFile.string(_guide, guide));
  archive.add(ArchiveFile.string(_reference, rendered));
  archive.add(ArchiveFile.string('pubspec.yaml', _pubspec()));
  archive.add(
    ArchiveFile.bytes(
      'examples/relay.zip',
      File('games/relay-1.0.0.zip').readAsBytesSync(),
    ),
  );
  if (check) {
    if (original != rendered ||
        !output.existsSync() ||
        output.readAsStringSync() != guide) {
      stderr.writeln('SDK 文档与运行时不一致，请执行 dart run tool/generate_game_sdk.dart');
      exitCode = 1;
    } else {
      stdout.writeln('SDK $version 文档与模板校验通过');
    }
    return;
  }
  final zip = File('build/game_sdk/tongzhuo-game-sdk-$version.zip');
  zip.parent.createSync(recursive: true);
  zip.writeAsBytesSync(ZipEncoder().encode(archive));
  if (original != rendered) file.writeAsStringSync(rendered);
  output.writeAsStringSync(guide);
  stdout.writeln(zip.path);
}
