/// Wire protocol level. Independent of the app and documentation versions.
const protocolVersion = 1;
typedef Json = Map<String, dynamic>;

const reconnectWindowMs = 120000;
const sessionTiming = {
  'heartbeatMs': 10000,
  'timeoutMs': 30000,
  'reconnectWindowMs': reconnectWindowMs,
};

/// Stable wire codes. Never interpolate client input into diagnostics.
final class RoomError implements Exception {
  const RoomError(this.code);
  final String code;
  (int, String) get detail => switch (code) {
    'INVALID_JOIN_TOKEN' => (401, '加入凭证无效，请重新扫码或向房主确认。'),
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
