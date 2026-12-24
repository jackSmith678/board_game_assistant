import 'dart:convert';

import 'package:game_protocol/game_protocol.dart';

Json decodeObject(String text) {
  if (text.length > maxClientBytes ||
      utf8.encode(text).length > maxClientBytes) {
    throw const RoomError('MESSAGE_TOO_LARGE');
  }
  final value = jsonDecode(text);
  if (value is! Json) throw invalid;
  return value;
}

class RateWindow {
  RateWindow(this.limit, this.interval);
  final int limit;
  final Duration interval;
  final _time = Stopwatch()..start();
  int _count = 0;
  bool get expired => _time.elapsed >= interval;
  bool get exhausted => !expired && _count >= limit;
  void take() {
    if (expired) {
      _time.reset();
      _count = 0;
    }
    if (++_count > limit) throw const RoomError('RATE_LIMITED');
  }
}
