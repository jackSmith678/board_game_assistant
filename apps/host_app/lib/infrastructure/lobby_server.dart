import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:game_core/game_core.dart';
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
  LobbyServer(this.room, this.assets, {required this.onChanged, this.gameHtml});
  final String? gameHtml;
  final RoomCoordinator room;
  final AssetWebHost assets;
  final void Function() onChanged;
  final _http = LocalHttpServer();
  late final _gateway = SocketGateway(room, _publish);
  final _sources = <String, RateWindow>{};
  final _pinFailures = <String, RateWindow>{};
  final _roomFailures = RateWindow(30, const Duration(minutes: 1));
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

  void _manage(void Function() command) {
    try {
      command();
    } finally {
      _publish();
    }
  }

  void startGame({Fields options = const {}}) =>
      _manage(() => room.startGame(options: options));
  void pause() => _manage(room.pause);
  void resume() => _manage(room.resume);
  void finish() => _manage(room.finish);
  void returnToLobby() => _manage(room.returnToLobby);
  void hostPlay(String matchId, String phaseId, Play action) =>
      _manage(() => room.hostPlay(matchId, phaseId, action));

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
      room.open(onTimedChange: _publish);
      _sent = room.version;
      _sweep = Timer.periodic(const Duration(seconds: 1), (_) {
        room.expire();
        _pinFailures.removeWhere((_, window) => window.expired);
        _sources.removeWhere((_, window) => window.expired);
        _publish();
      });
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  Response _static(Request req) {
    if (req.url.pathSegments.firstOrNull == 'game') {
      if (gameHtml == null ||
          req.method != 'GET' ||
          req.url.path != 'game/index.html' ||
          req.url.hasQuery) {
        return Response.notFound('');
      }
      return Response.ok(
        gameHtml,
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'cache-control': 'no-store',
          'referrer-policy': 'no-referrer',
          'x-content-type-options': 'nosniff',
          'content-security-policy': "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; font-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'self'",
        },
      );
    }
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
  RateWindow _window(Request req, Map<String, RateWindow> windows, int limit) {
    final info = req.context['shelf.io.connection_info'] as HttpConnectionInfo?;
    final ip = info?.remoteAddress.address ?? 'unknown';
    if (!windows.containsKey(ip) && windows.length >= 256) {
      throw const RoomError('SERVER_BUSY');
    }
    return windows.putIfAbsent(
      ip,
      () => RateWindow(limit, const Duration(minutes: 1)),
    );
  }

  // Manual PIN checks share a budget across both HTTP entry points. QR links
  // and established sessions do not depend on the PIN budget.
  void _authorize(Request req, String key, {required bool summary}) {
    final failures = key.length == 6
        ? _window(req, _pinFailures, room.config.pinFailuresPerMinute)
        : null;
    if (failures != null && (failures.exhausted || _roomFailures.exhausted)) {
      throw const RoomError('RATE_LIMITED');
    }
    try {
      if (summary) {
        room.authorizeSummary(key);
      } else {
        room.authorizeJoin(key);
      }
    } on RoomError catch (e) {
      if (failures != null && e.code == 'INVALID_JOIN_TOKEN') {
        failures.take();
        _roomFailures.take();
      }
      rethrow;
    }
  }

  Future<Json> _body(Request req) async {
    if (req.mimeType != 'application/json') {
      throw const RoomError('UNSUPPORTED_MEDIA_TYPE');
    }
    final bytes = <int>[];
    await for (final chunk in req.read().timeout(const Duration(seconds: 5))) {
      if (bytes.length + chunk.length > maxClientBytes) {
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
        _authorize(req, key, summary: true);
        return ok(room.summary());
      }
      if (path == 'api/config') {
        room.session(key);
        return ok({
          'protocolVersion': protocolVersion,
          'assetVersion': '0.6.5',
          ...room.config.timing,
        });
      }
      if (path == 'api/join') {
        _window(req, _sources, room.config.joinsPerMinute).take();
      }
      final body = await _body(req);
      id = requestId(body);
      checkVersion(body);
      if (path == 'api/join') {
        _authorize(req, key, summary: false);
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
      if (!isVersion(body['lastStateVersion']) || body.length != 4) {
        throw invalid;
      }
      return ok({
        'roomId': room.id,
        'playerId': session.playerId,
        ...room.config.timing,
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
    _pinFailures.clear();
    try {
      await _gateway.close();
    } finally {
      await _http.stop();
    }
  }
}
