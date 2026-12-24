import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

enum ServiceState { stopped, starting, running, stopping, error }

final class LocalHttpServer {
  HttpServer? _http;
  int? get port => _http?.port;
  ServiceState state = ServiceState.stopped;
  List<String> addresses = const [];
  Future<void> start(Handler handler, {int preferred = 8080}) async {
    if (state != ServiceState.stopped && state != ServiceState.error) {
      throw StateError('Already active');
    }
    state = ServiceState.starting;
    try {
      HttpServer listener;
      try {
        listener = await HttpServer.bind(InternetAddress.anyIPv4, preferred);
      } on SocketException {
        if (preferred == 0) rethrow;
        listener = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      }
      if (state != ServiceState.starting) {
        await listener.close(force: true);
        throw StateError('Cancelled');
      }
      _http = listener;
      listener.idleTimeout = const Duration(seconds: 15);
      io.serveRequests(listener, (request) {
        final host = request.headers['host'];
        if (state != ServiceState.running) return Response(503);
        if (host != '127.0.0.1:$port' &&
            !addresses.any((ip) => host == '$ip:$port')) {
          return Response.forbidden('');
        }
        if ((request.method != 'GET' ||
                request.url.path == 'ws' ||
                request.headers.containsKey('upgrade')) &&
            request.headers['origin'] != 'http://$host') {
          return Response.forbidden('');
        }
        return handler(request);
      });
      state = ServiceState.running;
    } catch (_) {
      await stop();
      state = ServiceState.error;
      rethrow;
    }
  }

  Future<void> stop() async {
    final listener = _http;
    _http = null;
    state = ServiceState.stopping;
    try {
      await listener?.close(force: true);
    } finally {
      state = ServiceState.stopped;
    }
  }
}
