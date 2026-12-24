/// Wire protocol level. Independent of the app and documentation versions.
const protocolVersion = 1;
typedef Json = Map<String, dynamic>;

/// Per-room transport policy. Defaults can be set at build time with --dart-define.
final class RealtimeConfig {
  const RealtimeConfig({
    this.handshakeMs = const int.fromEnvironment(
      'HANDSHAKE_MS',
      defaultValue: 5000,
    ),
    this.heartbeatMs = const int.fromEnvironment(
      'HEARTBEAT_MS',
      defaultValue: 10000,
    ),
    this.timeoutMs = const int.fromEnvironment(
      'HEARTBEAT_TIMEOUT_MS',
      defaultValue: 30000,
    ),
    this.reconnectWindowMs = const int.fromEnvironment(
      'RECONNECT_WINDOW_MS',
      // Leave time to rejoin Wi-Fi and finish the handshake after two hours.
      defaultValue: 125 * 60 * 1000,
    ),
    this.retryBaseMs = 1000,
    this.retryMaxMs = 8000,
    this.messagesPerSecond = 10,
    this.joinsPerMinute = 30,
    this.pendingLimit = 16,
    this.pinFailuresPerMinute = 5,
  });
  final int handshakeMs, heartbeatMs, timeoutMs, reconnectWindowMs;
  final int retryBaseMs, retryMaxMs;
  final int messagesPerSecond,
      joinsPerMinute,
      pendingLimit,
      pinFailuresPerMinute;

  // A join that never established a socket must not reserve a seat for hours.
  int get initialConnectionWindowMs {
    final cap = const Duration(minutes: 2).inMilliseconds;
    return reconnectWindowMs < cap ? reconnectWindowMs : cap;
  }

  void validate() {
    if (timing.values.any((v) => v <= 0 || v > 2147483647) ||
        timeoutMs <= heartbeatMs ||
        retryMaxMs < retryBaseMs ||
        messagesPerSecond < 1 ||
        joinsPerMinute < 1 ||
        pendingLimit < 1 ||
        pinFailuresPerMinute < 1) {
      throw ArgumentError('Invalid room transport configuration');
    }
  }

  Map<String, int> get timing => {
    'handshakeMs': handshakeMs,
    'heartbeatMs': heartbeatMs,
    'timeoutMs': timeoutMs,
    'reconnectWindowMs': reconnectWindowMs,
    'retryBaseMs': retryBaseMs,
    'retryMaxMs': retryMaxMs,
  };
}

const maxClientBytes = 16 * 1024;
const maxServerBytes = 128 * 1024;
const invalid = RoomError('INVALID_REQUEST');

String requestId(Json data) {
  final id = data['requestId'];
  if (id is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(id)) {
    throw invalid;
  }
  return id;
}

void checkVersion(Json data) {
  if (data['protocolVersion'] is! int ||
      data['protocolVersion'] != protocolVersion) {
    throw const RoomError('UNSUPPORTED_PROTOCOL');
  }
}

bool isVersion(Object? v) => v is int && v >= 0 && v <= 9007199254740991;

// A target may be named targetPlayerId. The actor only comes from the session.
const _actorClaims = {
  'playerId',
  'actorId',
  'role',
  'seatIndex',
  'isHost',
  'permissions',
  'hostId',
};

/// Decode the client side of the v1 envelope before dispatching to a bound peer.
final class ClientMessage {
  ClientMessage._(this.type, this.roomId, this.payload);
  final String type, roomId;
  final Json payload;
  factory ClientMessage.parse(Json data) {
    checkVersion(data);
    requestId(data);
    final room = data['roomId'], type = data['type'], p = data['payload'];
    if (data.length != 6 ||
        !isVersion(data['timestamp']) ||
        room is! String ||
        room.isEmpty ||
        type is! String ||
        p is! Json) {
      throw invalid;
    }
    final valid = switch (type) {
      'session.hello' =>
        p['sessionToken'] is String &&
            (p.length == 1 ||
                (p.length == 2 && isVersion(p['lastStateVersion']))),
      'player.ready' => p.length == 1 && p['isReady'] is bool,
      'room.sync' => p.length == 1 && isVersion(p['lastStateVersion']),
      'session.ping' => p.isEmpty,
      'game.action' =>
        p.length == 4 &&
            p['params'] is Json &&
            !(p['params'] as Json).keys.any(_actorClaims.contains) &&
            [
              'matchId',
              'phaseId',
              'actionType',
            ].every((k) => p[k] is String && (p[k] as String).isNotEmpty),
      // Always denied by the browser gateway, irrespective of command parameters.
      'host.command' => true,
      _ => false,
    };
    if (!valid) throw invalid;
    return ClientMessage._(type, room, p);
  }
}

Json serverMessage(
  String type,
  Json payload, {
  required String roomId,
  required int version,
  String? id,
}) => {
  'type': type,
  'requestId': id,
  'protocolVersion': protocolVersion,
  'timestamp': DateTime.now().millisecondsSinceEpoch,
  'roomId': roomId,
  'stateVersion': version,
  'payload': payload,
};

/// Stable wire codes. Never interpolate client input into diagnostics.
final class RoomError implements Exception {
  const RoomError(this.code);
  final String code;
  (int, String) get detail => switch (code) {
    'INVALID_JOIN_TOKEN' => (401, '加入凭证无效，请使用 6 位加入凭证或重新扫码。房间号无法入座。'),
    'SESSION_EXPIRED' => (401, '会话已过期，请重新加入。'),
    'NOT_AUTHORIZED' => (403, '此操作仅限房主。'),
    'ROOM_NOT_FOUND' => (404, '找不到该房间，请重新扫码。'),
    'PLAYER_NOT_FOUND' => (404, '该玩家已离开。'),
    'ROOM_FULL' => (409, '房间已满，请联系房主。'),
    'ROOM_LOCKED' => (409, '房间已锁定，请联系房主。'),
    'ROOM_CLOSED' => (409, '房主已关闭房间。'),
    'INVALID_STATE' => (409, '当前状态不允许此操作。'),
    'REQUEST_ID_CONFLICT' => (409, '请求编号已用于其他操作。'),
    'DUPLICATE_REQUEST' => (409, '已处理该加入请求，请恢复原会话或联系房主。'),
    'NICKNAME_TAKEN' => (422, '昵称已被使用，请换一个。'),
    'HANDSHAKE_TIMEOUT' => (408, '握手超时，请重新连接。'),
    'INVALID_PHASE' => (409, '回合已经变化，请按最新提示操作。'),
    'NOT_YOUR_TURN' => (409, '还没轮到你。'),
    'INVALID_ACTION' => (422, '操作无效，请检查输入和当前可选范围。'),
    'STALE_MATCH' => (409, '对局已结束或尚未开始。'),
    'UNSUPPORTED_PROTOCOL' => (400, '版本不匹配，请刷新页面。'),
    'MESSAGE_TOO_LARGE' => (413, '请求过大。'),
    'UNSUPPORTED_MEDIA_TYPE' => (415, '需要 JSON 请求。'),
    'RATE_LIMITED' => (429, '操作太快，请稍后再试。'),
    'SERVER_BUSY' => (503, '服务繁忙，请稍后重试。'),
    'INTERNAL_ERROR' => (500, '处理失败，请稍后重试。'),
    _ => (400, '请检查输入、昵称和头像。'),
  };
  Json get payload => {'errorCode': code, 'message': detail.$2};
  @override
  String toString() => code;
}
