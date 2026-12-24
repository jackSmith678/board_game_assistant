import 'dart:convert';

import 'package:game_protocol/game_protocol.dart';

const invalid = RoomError('INVALID_REQUEST');
const maxBytes = 16 * 1024;

Json decodeObject(String text) {
  if (text.length > maxBytes || utf8.encode(text).length > maxBytes) {
    throw const RoomError('MESSAGE_TOO_LARGE');
  }
  final value = jsonDecode(text);
  if (value is! Json) throw invalid;
  return value;
}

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

class RateWindow {
  RateWindow(this.limit, this.interval);
  final int limit;
  final Duration interval;
  final _time = Stopwatch()..start();
  int _count = 0;
  bool get expired => _time.elapsed >= interval;
  void take() {
    if (expired) {
      _time.reset();
      _count = 0;
    }
    if (++_count > limit) throw const RoomError('RATE_LIMITED');
  }
}
