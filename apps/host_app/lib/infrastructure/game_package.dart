import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:game_core/game_core.dart';
import 'package:game_runtime/game_runtime.dart';

/// Only signed, bounded files can reach the runtime. ZIP paths are never
/// used to decide where to write files or what HTTP resources to serve.
final class GamePackage {
  GamePackage._(this.metadata, this._files, this.publisher);
  final GameMetadata metadata;
  final Map<String, List<int>> _files;
  final String publisher;
  String get server => utf8.decode(_files[GameManifest.server]!);
  String get html => utf8.decode(_files[GameManifest.web]!);
  static const maxBytes = 2 * 1024 * 1024;
  static const _invalid = FormatException('游戏包损坏、文件超限或目录结构不符合 SDK 1.0');
  static const _keys = {
    'Ck0WB4Jx8d3bfDrX+4eP/NI8tNK0zO0cunHapKFyVSY=',
    String.fromEnvironment('GAME_PUBLIC_KEY'),
  };

  static Future<GamePackage> download(String address) async {
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('请使用不含身份信息或片段的 HTTPS 直链');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..autoUncompress = false;
    try {
      final bytes = await _readResponse(
        client,
        uri,
      ).timeout(const Duration(seconds: 30));
      return await decode(bytes);
    } on TimeoutException {
      throw const FormatException('下载超时，请检查网络');
    } on IOException {
      throw const FormatException('无法下载，请检查链接和网络');
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<int>> _readResponse(HttpClient client, Uri uri) async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const FormatException('请使用直接返回 ZIP 的链接，不支持跳转');
    }
    if (response.contentLength > maxBytes) throw _invalid;
    final data = BytesBuilder(copy: false);
    await for (final bytes in response) {
      if (data.length + bytes.length > maxBytes) throw _invalid;
      data.add(bytes);
    }
    return data.takeBytes();
  }

  static Future<GamePackage> decode(List<int> bytes) async {
    if (bytes.length > maxBytes) throw _invalid;
    final files = <String, List<int>>{};
    try {
      final directory = ZipDirectory();
      for (final h in directory.headers(
        InputMemoryStream(bytes),
        verify: true,
      )) {
        final name = h.filename, limit = GameManifest.limits[name];
        final mode = (h.externalFileAttributes >> 16) & 0xf000;
        if (limit == null ||
            files.containsKey(name) ||
            h.uncompressedSize <= 0 ||
            h.uncompressedSize > limit ||
            (mode != 0 && mode != 0x8000) ||
            h.generalPurposeBitFlag & 1 != 0 ||
            ![0, 8].contains(h.compressionMethod)) {
          throw _invalid;
        }
        final file = h.file!;
        if (file.flags & 1 != 0 ||
            file.unsupportedMethod != null ||
            ![
              CompressionType.deflate,
              CompressionType.none,
            ].contains(file.compressionMethod)) {
          throw _invalid;
        }
        file.verify = true;
        file.throwOnError = true;
        files[name] = file.getStream().toUint8List();
      }
    } catch (_) {
      throw _invalid;
    }
    return _verify(files);
  }

  static Future<GamePackage> open(Directory dir) async {
    final files = <String, List<int>>{};
    for (final entry in GameManifest.limits.entries) {
      final file = File('${dir.path}/${entry.key}');
      if (await file.length() > entry.value) throw _invalid;
      files[entry.key] = await file.readAsBytes();
    }
    return _verify(files);
  }

  static Future<GamePackage> _verify(Map<String, List<int>> files) async {
    if (files.length != GameManifest.limits.length ||
        files[GameManifest.signature]?.length != 64) {
      throw _invalid;
    }
    final message = GameManifest.message(files);
    for (final key in _keys.where((k) => k.isNotEmpty)) {
      final sig = Signature(
        files[GameManifest.signature]!,
        publicKey: SimplePublicKey(
          base64Decode(key),
          type: KeyPairType.ed25519,
        ),
      );
      if (!await Ed25519().verify(message, signature: sig)) continue;
      final Object? raw;
      try {
        for (final path in GameManifest.files) {
          if (utf8.decode(files[path]!).trim().isEmpty) throw _invalid;
        }
        raw = jsonDecode(utf8.decode(files['manifest.json']!));
      } catch (_) {
        throw _invalid;
      }
      return GamePackage._(GameManifest.parse(raw), files, key);
    }
    throw const FormatException('签名无效或发布者不受信任，未安装');
  }

  Future<void> extract(Directory target) async {
    for (final name in GameManifest.limits.keys) {
      final file = File('${target.path}/$name');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(_files[name]!, flush: true);
    }
  }
}
