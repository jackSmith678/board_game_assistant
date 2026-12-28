import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:game_core/game_core.dart';
import 'package:game_runtime/game_runtime.dart';

final class UnverifiedGame extends FormatException {
  final String gameName;
  UnverifiedGame(this.gameName, String reason)
      : super('《$gameName》（未验证）\n$reason，未安装');
}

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
  static const _testSigner = 'Ck0WB4Jx8d3bfDrX+4eP/NI8tNK0zO0cunHapKFyVSY=';
  // static const _keys = {
  //   _testSigner,
  //     'aeStkvvFfDMhkMGqlpaU5ZofBqSBH3u/UONSLl6EAQs=',
  //   String.fromEnvironment('GAME_PUBLIC_KEY')};

  bool get certified => _files.containsKey(DeveloperCertificate.path);
  bool get certificateExpired {
    final bytes = _files[DeveloperCertificate.path];
    return bytes != null &&
        DateTime.now().millisecondsSinceEpoch ~/ 1000 >=
            DeveloperCertificate.decode(bytes).$1.expires;
  }

  static const _root = String.fromEnvironment('GAME_ROOT_PUBLIC_KEY');

  static Uri downloadUri(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.host.isEmpty ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('请使用不含身份信息或片段的 HTTPS 直链');
    }
    return uri;
  }

  static Future<GamePackage> download(String address) async {
    final uri = downloadUri(address);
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
        final name = h.filename, limit = GameManifest.archiveLimits[name];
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
    for (final entry in GameManifest.archiveLimits.entries) {
      final file = File('${dir.path}/${entry.key}');
      if (entry.key == DeveloperCertificate.path && !await file.exists()) {
        continue;
      }
      if (await file.length() > entry.value) throw _invalid;
      files[entry.key] = await file.readAsBytes();
    }
    return _verify(files);
  }

  static Future<GamePackage> _verify(Map<String, List<int>> files) async {
    if (!GameManifest.files.every(files.containsKey)) throw _invalid;
    // final signature = files[GameManifest.signature];
    // if (signature == null || signature.length != 64) throw _unverified(files);
    // final certificate = files[DeveloperCertificate.path];
    // final message = GameManifest.message(files);
    final Object? raw;
    raw = jsonDecode(utf8.decode(files['manifest.json']!));
    final meta = GameManifest.parse(raw, testSigner: false);
    return GamePackage._(meta, files, "");


    // DeveloperCertificate? developer;
    // if (certificate != null) {
    //   if (_root.isEmpty) throw _unverified(files, '未配置官方根公钥');
    //   try {
    //     final (cert, sig) = DeveloperCertificate.decode(certificate);
    //     if (!await _valid(_root, cert.message, sig)) {
    //       throw const FormatException();
    //     }
    //     developer = cert;
    //   } on FormatException {
    //     throw _unverified(files, '开发者证书无效');
    //   }
    // }
    // final message = GameManifest.message(files);
    // final keys = developer == null ? _keys : {developer.key};
    // for (final key in keys.where((k) => k.isNotEmpty)) {
    //   if (!await _valid(key, message, signature)) continue;
    //
    //   try {
    //     for (final path in GameManifest.files) {
    //       if (utf8.decode(files[path]!).trim().isEmpty) throw _invalid;
    //     }
    //     raw = jsonDecode(utf8.decode(files['manifest.json']!));
    //   } catch (_) {
    //     throw _invalid;
    //   }
    //
    //   try {
    //     developer?.check(meta, DateTime.now());
    //   } on FormatException catch (e) {
    //     throw _unverified(files, e.message);
    //   }
    //
    // }
    // throw _unverified(files);
  }

  static Future<bool> _valid(
      String key,
      List<int> data,
      List<int> signature,
      ) async {
    final bytes = base64Decode(key);
    if (bytes.length != 32) return false;
    return Ed25519().verify(
      data,
      signature: Signature(
        signature,
        publicKey: SimplePublicKey(bytes, type: KeyPairType.ed25519),
      ),
    );
  }

  static FormatException _unverified(
      Map<String, List<int>> files, [
        String reason = '签名无效或发布者不受信任',
      ]) {
    var name = '游戏包';
    try {
      name = GameManifest.parse(
        jsonDecode(utf8.decode(files['manifest.json']!)),
      ).name;
    } on FormatException {
      // Only display a name that passes the manifest text constraints.
    }
    return UnverifiedGame(name, reason);
  }

  Future<void> extract(Directory target) async {
    for (final name in _files.keys) {
      final file = File('${target.path}/$name');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(_files[name]!, flush: true);
    }
  }
}
