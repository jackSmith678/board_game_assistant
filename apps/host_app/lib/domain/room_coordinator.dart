import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:unorm_dart/unorm_dart.dart' as unicode;

final _random = Random.secure();
String secureId() => base64Url
    .encode(List.generate(16, (_) => _random.nextInt(256)))
    .replaceAll('=', '');
int _now() => DateTime.now().millisecondsSinceEpoch;
List<int> _digest(String value) => sha256.convert(utf8.encode(value)).bytes;
bool _same(List<int> a, List<int> b) {
  int mismatch = 0;
  for (var i = 0; i < a.length; i++) {
    mismatch |= a[i] ^ b[i];
  }
  return mismatch == 0;
}

final class PlayerSession {
  PlayerSession._(this.playerId, this._hash, this._expires);
  final String playerId;
  final List<int> _hash;
  int? _expires;
  final _requests = <String, ({bool ready, int version})>{};
}

/// All validations and mutations are synchronous. Network I/O happens only
/// after a command has returned, so two callers cannot take the same seat.
final class RoomCoordinator {
  RoomCoordinator({
    required this._mode,
    required this.capacity,
    required String invitation,
    int Function()? clock,
  }) : _invite = _digest(invitation),
       _clock = clock ?? _now {
    if (capacity < 2 || capacity > 10 || invitation.isEmpty) {
      throw const RoomError('INVALID_REQUEST');
    }
  }
  final int Function() _clock;
  final int capacity;
  final id = secureId();
  final code = _random.nextInt(1000000).toString().padLeft(6, '0');
  final _seats = <String, Seat>{};
  final _sessions = <String, PlayerSession>{};
  final _joins = <String>{};
  List<int>? _invite;
  RoomStatus _status = RoomStatus.creating;
  HostMode _mode;
  bool _locked = false;
  String? _hostPlayerId;
  int _version = 0;
  int get version => _version;
  bool get locked => _locked;
  RoomStatus get status => _status;
  HostMode get mode => _mode;
  String? get hostPlayerId => _hostPlayerId;
  List<Seat> get players =>
      _seats.values.toList()
        ..sort((a, b) => a.seatIndex.compareTo(b.seatIndex));

  void _live() {
    if (_status == RoomStatus.closed) throw const RoomError('ROOM_CLOSED');
  }

  void _waiting() {
    _live();
    if (_status != RoomStatus.waiting) throw const RoomError('INVALID_STATE');
  }

  void validateRoom(Object? roomId) {
    _live();
    if (roomId != id) throw const RoomError('ROOM_NOT_FOUND');
  }

  void open() {
    _live();
    if (_status != RoomStatus.creating) throw const RoomError('INVALID_STATE');
    if (_mode == HostMode.player) _addHost();
    _status = RoomStatus.waiting;
    _version = 1;
  }

  Seat _seat(String nickname, String avatar, {bool local = false}) {
    if (_seats.length >= capacity) throw const RoomError('ROOM_FULL');
    int i = 0;
    while (_seats.values.any((s) => s.seatIndex == i)) {
      i++;
    }
    final seat = Seat(secureId(), i, nickname, avatar, connected: local);
    _seats[seat.playerId] = seat;
    return seat;
  }

  void _addHost() {
    _hostPlayerId = _seat('房主', 'star', local: true).playerId;
  }

  void authorizeJoin(String token) {
    _live();
    if (!_same(_digest(token), _invite!)) {
      throw const RoomError('INVALID_JOIN_TOKEN');
    }
  }

  void authorizeSummary(String token) {
    _live();
    final digest = _digest(token);
    if (!_same(digest, _invite!) && _findSession(digest) == null) {
      throw const RoomError('INVALID_JOIN_TOKEN');
    }
  }

  PlayerSession session(String token) {
    _live();
    return _findSession(_digest(token)) ??
        (throw const RoomError('SESSION_EXPIRED'));
  }

  PlayerSession? _findSession(List<int> digest) {
    for (final s in _sessions.values) {
      if (_same(digest, s._hash)) {
        _active(s);
        return s;
      }
    }
    return null;
  }

  void _active(PlayerSession s) {
    _live();
    if (_sessions[s.playerId] != s ||
        (s._expires != null && s._expires! <= _clock())) {
      throw const RoomError('SESSION_EXPIRED');
    }
  }

  Json join(
    String token,
    String roomId,
    String requestId,
    String nickname,
    String avatar,
  ) {
    authorizeJoin(token);
    validateRoom(roomId);
    if (_joins.contains(requestId)) throw const RoomError('DUPLICATE_REQUEST');
    _waiting();
    if (_locked) throw const RoomError('ROOM_LOCKED');
    if (_joins.length >= 4096) throw const RoomError('SERVER_BUSY');
    if (nickname.length > 128 ||
        RegExp(
          r'[\x00-\x1f\x7f-\x9f\u200B-\u200F\u2028-\u202E\u2066-\u2069\uFEFF]',
        ).hasMatch(nickname)) {
      throw const RoomError('INVALID_REQUEST');
    }
    final name = unicode.nfc(nickname.trim());
    if (name.isEmpty || name.runes.length > 16 || !avatars.contains(avatar)) {
      throw const RoomError('INVALID_REQUEST');
    }
    if (name == '房主' || _seats.values.any((s) => s.nickname == name)) {
      throw const RoomError('NICKNAME_TAKEN');
    }
    final key = secureId();
    final seat = _seat(name, avatar);
    _joins.add(requestId);
    _sessions[seat.playerId] = PlayerSession._(
      seat.playerId,
      _digest(key),
      _clock() + reconnectWindowMs,
    );
    _version++;
    return {
      'roomId': id,
      'playerId': seat.playerId,
      'sessionToken': key,
      'stateVersion': version,
    };
  }

  void connect(PlayerSession s) {
    _active(s);
    s._expires = null;
    final p = _seats[s.playerId]!;
    if (!p.connected) {
      p.connected = true;
      _version++;
    }
  }

  void disconnect(PlayerSession s) {
    if (_sessions[s.playerId] != s || s._expires != null) return;
    _seats[s.playerId]!.connected = false;
    s._expires = _clock() + reconnectWindowMs;
    _version++;
  }

  int ready(PlayerSession s, String requestId, bool value) {
    _active(s);
    final previous = s._requests[requestId];
    if (previous != null) {
      if (previous.ready != value) throw const RoomError('REQUEST_ID_CONFLICT');
      return previous.version;
    }
    _waiting();
    if (s._requests.length >= 8192) throw const RoomError('SERVER_BUSY');
    final seat = _seats[s.playerId]!;
    if (!seat.connected) throw const RoomError('INVALID_STATE');
    if (seat.isReady != value) {
      seat.isReady = value;
      _version++;
    }
    s._requests[requestId] = (ready: value, version: version);
    return version;
  }

  void hostReady(bool ready) {
    _waiting();
    final seat = _seats[_hostPlayerId];
    if (seat == null) throw const RoomError('NOT_AUTHORIZED');
    if (seat.isReady != ready) {
      seat.isReady = ready;
      _version++;
    }
  }

  void lock(bool locked) {
    _waiting();
    if (locked != _locked) {
      _locked = locked;
      _version++;
    }
  }

  void changeMode(HostMode mode) {
    _waiting();
    if (mode == _mode) return;
    if (mode == HostMode.player) {
      _addHost();
    } else {
      _seats.remove(_hostPlayerId);
      _hostPlayerId = null;
    }
    _mode = mode;
    for (final seat in _seats.values) {
      seat.isReady = false;
    }
    _version++;
  }

  void prepare() {
    _waiting();
    if (_seats.length < 2 ||
        _seats.values.any((p) => !p.connected || !p.isReady)) {
      throw const RoomError('INVALID_STATE');
    }
    _status = RoomStatus.preparing;
    _version++;
  }

  void kick(String playerId) {
    _waiting();
    if (_sessions.remove(playerId) == null) {
      throw const RoomError('PLAYER_NOT_FOUND');
    }
    _seats.remove(playerId);
    _version++;
  }

  void leave(PlayerSession s) {
    _active(s);
    kick(s.playerId);
  }

  void expire() {
    if (_status != RoomStatus.waiting) return;
    final now = _clock();
    for (final s in _sessions.values.toList()) {
      if (s._expires != null && s._expires! <= now) kick(s.playerId);
    }
  }

  void close() {
    if (_status == RoomStatus.closed) return;
    _status = RoomStatus.closed;
    _invite = null;
    _joins.clear();
    _sessions.clear();
    _seats.clear();
    _hostPlayerId = null;
    _version++;
  }

  Json summary() => {
    'roomId': id,
    'roomCode': code,
    'status': status.name,
    'gameId': 'number_guess',
    'playerCount': _seats.length,
    'maxPlayers': capacity,
    'isLocked': locked,
  };
  Json snapshot() => {
    'status': status.name,
    'gameId': 'number_guess',
    'hostMode': mode.name,
    'maxPlayers': capacity,
    'isLocked': locked,
    'players': players.map((s) => s.toJson()).toList(),
    'matchId': null,
    'phaseId': null,
    'publicState': null,
    'privateState': null,
    'hostViewState': null,
  };
}
