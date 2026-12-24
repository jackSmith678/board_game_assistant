import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../domain/room_coordinator.dart';
import 'asset_web_host.dart';
import 'local_http_server.dart';
import 'socket_gateway.dart';
import 'wire.dart';

final class LobbyServer {
  LobbyServer(this.room, this.assets, {required this.onChanged});
  final RoomCoordinator room;
  final AssetWebHost assets;
  final void Function() onChanged;
  final _http = LocalHttpServer();
  late final _gateway = SocketGateway(room, _publish);
  final _sources = <String, RateWindow>{};
  Timer? _sweep;
  int _sent = 0;
  Future<void>? _closing;

  int get port => _http.port!;
  set addresses(List<String> value) => _http.addresses = value;
  void _publish() {
    if (room.status == RoomStatus.closed || room.version == _sent) return;
    _sent = room.version;
    _gateway.broadcast();
    onChanged();
  }

  void lock(bool value) {
    room.lock(value);
    _publish();
  }

  void changeMode(HostMode mode) {
    room.changeMode(mode);
    _publish();
  }

  void hostReady(bool value) {
    room.hostReady(value);
    _publish();
  }

  void kick(String playerId) {
    room.kick(playerId);
    _gateway.revoke(playerId, 'PLAYER_KICKED');
    _publish();
  }

  Future<void> start(List<String> addresses, {int preferred = 8080}) async {
    if (room.status != RoomStatus.creating) {
      throw const RoomError('INVALID_STATE');
    }
    try {
      if (addresses.isEmpty) throw const SocketException('No LAN address');
      await assets.check();
      if (_closing != null) throw const RoomError('ROOM_CLOSED');
      this.addresses = addresses;
      final router = Router()
        ..get('/ws', _gateway.upgrade)
        ..get('/api/health', _api)
        ..get('/api/room', _api)
        ..get('/api/config', _api)
        ..post('/api/join', _api)
        ..post('/api/leave', _api)
        ..post('/api/reconnect', _api)
        ..all('/<path|.*>', _static);
      await _http.start(router.call, preferred: preferred);
      room.open();
      _sent = room.version;
      _sweep = Timer.periodic(const Duration(seconds: 1), (_) {
        room.expire();
        _sources.removeWhere((_, window) => window.expired);
        _publish();
      });
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  Response _static(Request req) {
    final response = assets.handle(req);
    if (response.mimeType != 'text/html') return response;
    // LocalHttpServer has already checked Host against the active IPs and port.
    return response.change(
      headers: {
        'referrer-policy': 'same-origin',
        'content-security-policy':
            "default-src 'self'; connect-src 'self' ws://${req.headers['host']}; frame-ancestors 'none'; base-uri 'none'; object-src 'none'",
      },
    );
  }

  Response _json(int status, Json data) => Response(
    status,
    body: jsonEncode(data),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      'x-content-type-options': 'nosniff',
    },
  );
  void _throttle(Request req) {
    final info = req.context['shelf.io.connection_info'] as HttpConnectionInfo?;
    final ip = info?.remoteAddress.address ?? 'unknown';
    if (!_sources.containsKey(ip) && _sources.length >= 256) {
      throw const RoomError('SERVER_BUSY');
    }
    _sources
        .putIfAbsent(ip, () => RateWindow(30, const Duration(minutes: 1)))
        .take();
  }

  Future<Json> _body(Request req) async {
    if (req.mimeType != 'application/json') {
      throw const RoomError('UNSUPPORTED_MEDIA_TYPE');
    }
    final bytes = <int>[];
    await for (final chunk in req.read().timeout(const Duration(seconds: 5))) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const RoomError('MESSAGE_TOO_LARGE');
      }
      bytes.addAll(chunk);
    }
    return decodeObject(utf8.decode(bytes));
  }

  Future<Response> _api(Request req) async {
    String? id;
    Response ok(Json data, {int status = 200}) =>
        _json(status, {'requestId': id, 'data': data});
    Response fail(RoomError error) =>
        _json(error.detail.$1, {'requestId': id, ...error.payload});
    try {
      if (room.status == RoomStatus.closed) {
        throw const RoomError('ROOM_CLOSED');
      }
      final path = req.url.path;
      if (req.url.hasQuery) throw invalid;
      if (path == 'api/health') {
        return ok({'status': 'ok', 'protocolVersion': protocolVersion});
      }
      final auth = req.headers['authorization'] ?? '';
      final key = auth.startsWith('Bearer ') ? auth.substring(7) : '';
      if (path == 'api/room') {
        if (key.isEmpty) throw const RoomError('INVALID_JOIN_TOKEN');
        room.authorizeSummary(key);
        return ok(room.summary());
      }
      if (path == 'api/config') {
        room.session(key);
        return ok({
          'protocolVersion': protocolVersion,
          'assetVersion': '0.2.0',
          ...sessionTiming,
        });
      }
      if (path == 'api/join') _throttle(req);
      final body = await _body(req);
      id = requestId(body);
      checkVersion(body);
      if (path == 'api/join') {
        room.authorizeJoin(key);
        if (body['nickname'] is! String ||
            body['avatarId'] is! String ||
            body['roomId'] is! String ||
            body.length != 5) {
          throw invalid;
        }
        final data = room.join(
          key,
          body['roomId'],
          id,
          body['nickname'],
          body['avatarId'],
        );
        _publish();
        return ok(data, status: 201);
      }
      final session = room.session(key);
      room.validateRoom(body['roomId']);
      if (path == 'api/leave') {
        if (body.length != 3) throw invalid;
        room.leave(session);
        _gateway.revoke(session.playerId, 'SESSION_EXPIRED');
        _publish();
        return ok({'left': true});
      }
      if (body['lastStateVersion'] is! int || body.length != 4) throw invalid;
      return ok({
        'roomId': room.id,
        'playerId': session.playerId,
        'stateVersion': room.version,
      });
    } on RoomError catch (e) {
      return fail(e);
    } on FormatException {
      return fail(invalid);
    } on TimeoutException {
      return fail(invalid);
    } catch (_) {
      return fail(const RoomError('INTERNAL_ERROR'));
    }
  }

  Future<void> stop() => _closing ??= _close();
  Future<void> _close() async {
    _sweep?.cancel();
    room.close();
    _sources.clear();
    try {
      await _gateway.close();
    } finally {
      await _http.stop();
    }
  }
}
