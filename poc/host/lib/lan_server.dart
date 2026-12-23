import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A diagnostic endpoint only. No identities, room operations or disk access.
class LanServer {
  LanServer(this.files, {this.onEvent});
  final Map<String, List<int>> files;
  final void Function(String)? onEvent;
  HttpServer? _http;
  List<String> addresses = const [];
  final _sockets = <WebSocketChannel>{};
  int? get port => _http?.port;
  int get clients => _sockets.length;

  Future<void> start({int preferred = 8080, InternetAddress? bind}) async {
    if (_http != null) throw StateError('Already listening');
    if (files['index.html']?.isNotEmpty != true) {
      throw StateError('Missing web bundle');
    }
    final address = bind ?? InternetAddress.anyIPv4;
    try {
      _http = await HttpServer.bind(address, preferred);
    } on SocketException {
      if (preferred == 0) rethrow;
      // Ask the OS for one available port, avoiding a scan or check/bind race.
      _http = await HttpServer.bind(address, 0);
      onEvent?.call('端口 $preferred 不可用，已改用 $port');
    }
    final routes = Router()
      ..get(
        '/api/health',
        (Request r) => Response.ok(
          jsonEncode({'status': 'ok', 'port': port}),
          headers: {
            'content-type': 'application/json',
            'cache-control': 'no-store',
          },
        ),
      )
      ..get('/ws', _upgrade)
      ..get('/<path|.*>', _page);

    io.serveRequests(_http!, (request) {
      final host = request.headers['host'];
      if (host != '127.0.0.1:$port' &&
          !addresses.any((ip) => host == '$ip:$port')) {
        return Response.forbidden('Invalid Host');
      }
      return routes.call(request);
    });
  }

  Response _page(Request request, String path) {
    final segments = request.url.pathSegments;
    if (segments.isNotEmpty && const {'ws', 'api'}.contains(segments.first)) {
      return Response.notFound('');
    }
    if (segments.any(
      (s) => s.contains('/') || s.contains('\\') || s.startsWith('.'),
    )) {
      return Response.notFound('');
    }
    final navigation =
        (request.headers['accept'] ?? '').contains('text/html') &&
        !path.contains('.');
    final name = path.isEmpty || navigation ? 'index.html' : path;
    final bytes = files[name];
    const types = {
      'html': 'text/html; charset=utf-8',
      'js': 'application/javascript; charset=utf-8',
      'css': 'text/css; charset=utf-8',
      'svg': 'image/svg+xml',
      'png': 'image/png',
      'woff2': 'font/woff2',
    };
    final mime = types[name.split('.').last];
    if (bytes == null || mime == null) return Response.notFound('');
    if (name == 'index.html') onEvent?.call('已发送离线页面');
    return Response.ok(
      bytes,
      headers: {
        'content-type': mime,
        'cache-control': 'no-store',
        'x-content-type-options': 'nosniff',
        'content-security-policy':
            "default-src 'self'; connect-src 'self' ws://${request.headers['host']}; object-src 'none'; frame-ancestors 'none'; base-uri 'none'",
      },
    );
  }

  FutureOr<Response> _upgrade(Request request) {
    if (request.headers['origin'] != 'http://${request.headers['host']}') {
      return Response.forbidden('Invalid origin');
    }
    if (clients >= 16) return Response(503);
    return webSocketHandler(
      (socket, _) => _accept(socket),
      pingInterval: const Duration(seconds: 10),
    )(request);
  }

  void _accept(WebSocketChannel socket) {
    if (_http == null || clients >= 16) {
      socket.sink.close(1000);
      return;
    }
    _sockets.add(socket);
    onEvent?.call('浏览器已连接');
    final window = Stopwatch()..start();
    var count = 0;
    void remove() {
      if (_sockets.remove(socket)) onEvent?.call('浏览器已断开');
    }

    socket.stream.listen(
      (raw) {
        if (!_sockets.contains(socket)) return;
        if (window.elapsedMilliseconds >= 1000) {
          window.reset();
          count = 0;
        }
        if (++count > 10 || raw is! String || raw.length > 256) {
          remove();
          socket.sink.close(4008);
          return;
        }
        try {
          final data = jsonDecode(raw);
          if (data case {'type': 'probe', 'seq': int seq}
              when seq > 0 && seq <= 999999 && data.length == 2) {
            socket.sink.add(raw);
            onEvent?.call('已回送 #$seq');
            return;
          }
        } on FormatException {
          // Never record an untrusted payload.
        }
        remove();
        socket.sink.close(4007);
      },
      onDone: remove,
      onError: (Object _) => remove(),
      cancelOnError: true,
    );
  }

  Future<void> stop() async {
    final http = _http;
    _http = null;
    final connections = _sockets.toList();
    _sockets.clear();
    await Future.wait([
      if (http != null) http.close(force: true),
      for (final ws in connections)
        ws.sink
            .close(1000, 'Host stopped')
            .timeout(const Duration(seconds: 1), onTimeout: () => null),
    ]);
  }
}
