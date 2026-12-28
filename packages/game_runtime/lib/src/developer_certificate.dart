part of '../game_runtime.dart';

/// One official signature delegates a game ID namespace to one signing key.
final class DeveloperCertificate {
  static const path = 'developer.json';
  static const limit = 2048;
  final String key, author, namespace;
  final int expires;
  DeveloperCertificate(this.key, this.author, this.namespace, this.expires) {
    final bytes = base64Decode(key);
    if (bytes.length != 32 ||
        base64Encode(bytes) != key ||
        author.trim().isEmpty ||
        author.length > 80 ||
        RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(author) ||
        namespace.length > 78 ||
        !RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$').hasMatch(namespace) ||
        expires <= 0 ||
        expires > 253402300799) {
      throw const FormatException('开发者证书字段无效');
    }
  }

  List<int> get message => utf8.encode(
    'tongzhuo-developer-v1\n${jsonEncode([key, author, namespace, expires])}',
  );

  List<int> encode(List<int> signature) => utf8.encode(
    jsonEncode([key, author, namespace, expires, base64Encode(signature)]),
  );

  static (DeveloperCertificate, List<int>) decode(List<int> bytes) {
    if (bytes.length <= limit) {
      final Object? data = jsonDecode(utf8.decode(bytes));
      if (data case [
        String key,
        String author,
        String namespace,
        int expires,
        String sig,
      ]) {
        final signature = base64Decode(sig);
        if (signature.length == 64) {
          return (
            DeveloperCertificate(key, author, namespace, expires),
            signature,
          );
        }
      }
    }
    throw const FormatException('开发者证书格式无效');
  }

  void check(GameMetadata game, DateTime now) {
    if (now.millisecondsSinceEpoch ~/ 1000 >= expires) {
      throw const FormatException('开发者证书已过期');
    }
    if (!game.id.startsWith('$namespace.') || game.source != author) {
      throw const FormatException('游戏 ID 或作者与开发者证书不符');
    }
  }
}
