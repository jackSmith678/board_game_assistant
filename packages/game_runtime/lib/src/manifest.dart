part of '../game_runtime.dart';

abstract final class GameManifest {
  static const server = 'server/main.js', web = 'web/index.html';
  static const files = ['manifest.json', server, web];
  static const signature = 'signature.ed25519';
  static const limits = {
    'manifest.json': 16384,
    server: 262144,
    web: 1048576,
    // signature: 64,
  };
  static const archiveLimits = {
    ...limits,
    DeveloperCertificate.path: DeveloperCertificate.limit,
  };
  static List<int> message(Map<String, List<int>> contents) => [
    ...utf8.encode('tongzhuo-sdk-1\n'),
    for (final name in [
      ...files,
      if (contents.containsKey(DeveloperCertificate.path))
        DeveloperCertificate.path,
    ]) ...[
      ...utf8.encode('$name ${contents[name]!.length}\n'),
      ...contents[name]!,
    ],
  ];
  static const _invalid = FormatException('游戏清单无效，请检查标识、版本、人数和入口');
  static GameMetadata parse(Object? data, {bool testSigner = false}) {
    if (data is! Fields) throw _invalid;
    if (data['sdkVersion'] != '1.0') {
      throw const FormatException('不兼容的游戏 SDK，请使用 1.0');
    }
    String text(String key, int max) {
      final value = data[key];
      if (value is! String ||
          value.trim().isEmpty ||
          value.length > max ||
          RegExp(r'[\x00-\x1f\u202a-\u202e\u2066-\u2069]').hasMatch(value)) {
        throw _invalid;
      }
      return value;
    }

    final id = text('id', 80), version = text('version', 26);
    final min = data['minPlayers'],
        max = data['maxPlayers'],
        minutes = data['minutes'],
        entry = data['entry'];
    final marked = data.containsKey('testBuild');
    if ((marked && data['testBuild'] != true) ||
        data.length != (marked ? 11 : 10) ||
        !RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$').hasMatch(id) ||
        !RegExp(r'^(0|[1-9][0-9]{0,7})(\.(0|[1-9][0-9]{0,7})){2}$')
            .hasMatch(version) ||
        min is! int ||
        max is! int ||
        min < 2 ||
        max > 10 ||
        min > max ||
        minutes is! int ||
        minutes < 1 ||
        minutes > 600 ||
        entry is! Fields ||
        entry.length != 2 ||
        entry['server'] != server ||
        entry['web'] != web) {
      throw _invalid;
    }
    final name = text('name', 40);
    const suffix = '（测试版）';
    return GameMetadata(
      id: id,
      version: version,
      name: (testSigner || marked) && !name.endsWith(suffix)
          ? '$name$suffix'
          : name,
      min: min,
      max: max,
      minutes: minutes,
      category: '游戏包',
      source: text('author', 80),
      rules: text('description', 512),
      contentVersion: version,
    );
  }
}
