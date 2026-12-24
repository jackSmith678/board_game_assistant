import 'dart:async';
import 'dart:convert';

import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../domain/room_coordinator.dart';
import 'wire.dart';

final class _Peer {
  _Peer(this.socket);
  final WebSocketChannel socket;
  PlayerSession? session;
  Timer? deadline;
}

final class SocketGateway {
  SocketGateway(this.room, this.changed);
  final RoomCoordinator room;
  final void Function() changed;
  final _clients = <_Peer>{};
  final _bound = <String, _Peer>{};
  // A new socket must keep the previous budget until the session expires.
  final _rates = Expando<RateWindow>();

  bool get _full => _clients.length - _bound.length >= room.config.pendingLimit;
  FutureOr<Response> upgrade(Request request) {
    if (_full || room.status == RoomStatus.closed) return Response(503);
    return webSocketHandler((ws, _) => _listen(ws))(request);
  }

  void _listen(WebSocketChannel socket) {
    if (_full || room.status == RoomStatus.closed) {
      socket.sink.close(1000);
      return;
    }
    final peer = _Peer(socket);
    _clients.add(peer);
    peer.deadline = Timer(Duration(milliseconds: room.config.handshakeMs), () {
      _error(peer, null, const RoomError('HANDSHAKE_TIMEOUT'));
    });
    socket.stream.listen(
      (raw) => _message(peer, raw),
      onError: (Object _) => _disconnected(peer),
      onDone: () => _disconnected(peer),
      cancelOnError: true,
    );
  }

  void _emit(
    _Peer peer,
    String type,
    Json payload, {
    String? id,
    int? version,
  }) {
    if (!_clients.contains(peer)) return;
    final data = serverMessage(
      type,
      payload,
      roomId: room.id,
      version: version ?? room.version,
      id: id,
    );
    try {
      final encoded = jsonEncode(data);
      if (encoded.length > maxServerBytes ||
          utf8.encode(encoded).length > maxServerBytes) {
        _error(peer, id, const RoomError('MESSAGE_TOO_LARGE'));
        return;
      }
      peer.socket.sink.add(encoded);
    } catch (_) {
      scheduleMicrotask(() => _disconnected(peer));
    }
  }

  void _watch(_Peer peer) {
    peer.deadline?.cancel();
    peer.deadline = Timer(Duration(milliseconds: room.config.timeoutMs), () {
      _emit(peer, 'session.reconnect_required', {
        'reason': 'HEARTBEAT_TIMEOUT',
      });
      unawaited(_finish(peer));
    });
  }

  void _message(_Peer peer, dynamic raw) {
    if (!_clients.contains(peer)) return;
    String? id;
    try {
      final session = peer.session;
      if (session != null) {
        final rate = _rates[session] ??= RateWindow(
          room.config.messagesPerSecond,
          const Duration(seconds: 1),
        );
        rate.take();
      }
      if (raw is! String) throw invalid;
      final data = decodeObject(raw);
      id = requestId(data);
      final msg = ClientMessage.parse(data);
      room.validateRoom(msg.roomId);
      final payload = msg.payload;
      final type = msg.type;
      if (session == null) {
        if (type != 'session.hello') throw const RoomError('SESSION_EXPIRED');
        final active = room.session(payload['sessionToken']);
        final before = room.version;
        room.connect(active);
        final old = _bound[active.playerId];
        _watch(peer);
        peer.session = active;
        _bound[active.playerId] = peer;
        if (old != null) _end(old, 'SESSION_REPLACED');
        _emit(peer, 'session.accepted', {
          'playerId': active.playerId,
          ...room.config.timing,
        }, id: id);
        if (before == room.version) {
          _snapshot(peer);
        } else {
          changed();
        }
        return;
      }
      if (_bound[session.playerId] != peer) return;
      if (type == 'host.command') throw const RoomError('NOT_AUTHORIZED');
      if (type == 'session.hello') throw invalid;
      _watch(peer);
      if (type == 'session.ping') {
        _emit(peer, 'session.pong', {
          'serverTime': DateTime.now().millisecondsSinceEpoch,
        }, id: id);
        return;
      }
      if (type == 'room.sync') {
        _snapshot(peer);
        return;
      }
      if (type != 'game.action' && type != 'player.ready') throw invalid;
      final game = type == 'game.action';
      final version = game
          ? room.gameAction(session, id, payload)
          : room.ready(session, id, payload['isReady']);
      _emit(
        peer,
        game ? 'game.action_result' : 'room.action_result',
        {'applied': true, 'stateVersion': version},
        id: id,
        version: version,
      );
      changed();
    } on RoomError catch (e) {
      _error(peer, id, e);
      changed(); // A deadline can elapse immediately before a rejected action.
    } on FormatException {
      _error(peer, id, invalid);
    } catch (_) {
      _error(peer, id, const RoomError('INTERNAL_ERROR'));
    }
  }

  void _error(_Peer peer, String? id, RoomError error) {
    _emit(peer, 'session.error', error.payload, id: id);
    if (peer.session == null ||
        error.code == 'MESSAGE_TOO_LARGE' ||
        error.code == 'UNSUPPORTED_PROTOCOL' ||
        error.code == 'RATE_LIMITED') {
      unawaited(_finish(peer));
    }
  }

  void _snapshot(_Peer peer) =>
      _emit(peer, 'room.snapshot', room.snapshot(peer.session!));
  void broadcast() {
    for (final peer in _bound.values.toList()) {
      _snapshot(peer);
    }
  }

  void revoke(String id, String reason) {
    final peer = _bound[id];
    if (peer != null) _end(peer, reason);
  }

  void _end(_Peer peer, String reason) {
    _emit(peer, 'session.ended', {'reason': reason});
    unawaited(_finish(peer));
  }

  void _disconnected(_Peer peer) {
    if (!_clients.remove(peer)) return;
    peer.deadline?.cancel();
    final session = peer.session;
    if (session != null && _bound[session.playerId] == peer) {
      _bound.remove(session.playerId);
      room.disconnect(session);
      if (room.status != RoomStatus.closed) changed();
    }
  }

  Future<void> _finish(_Peer peer) async {
    _disconnected(peer);
    try {
      await peer.socket.sink.close(1000).timeout(const Duration(seconds: 1));
    } catch (_) {
      /* The transport may already be closed. */
    }
  }

  Future<void> close() async {
    await Future.wait(
      _clients.toList().map((peer) {
        if (peer.session != null) {
          _emit(peer, 'room.closed', {'reason': 'ROOM_CLOSED'});
        }
        return _finish(peer);
      }),
    );
  }
}
