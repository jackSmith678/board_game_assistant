import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:unorm_dart/unorm_dart.dart' as unicode;

final _random = Random.secure();
String secureId() => base64Url
    .encode(List.generate(16, (_) => _random.nextInt(256)))
    .replaceAll('=', '');
String sixDigits({String? except}) {
  String digits;
  do {
    digits = _random.nextInt(1000000).toString().padLeft(6, '0');
  } while (digits == except);
  return digits;
}

int _now() => DateTime.now().millisecondsSinceEpoch;
List<int> _digest(String value) => sha256.convert(utf8.encode(value)).bytes;
bool _same(List<int> a, List<int> b) {
  int mismatch = 0;
  for (var i = 0; i < a.length; i++) {
    mismatch |= a[i] ^ b[i];
  }
  return mismatch == 0;
}

// Key order and transport timestamps do not affect retry identity. Keep
// only a fixed-size fingerprint, never a second copy of private action data.
Object? _canonical(Object? value) {
  if (value is Json) {
    final keys = value.keys.toList()..sort();
    return {for (final k in keys) k: _canonical(value[k])};
  }
  if (value is List) return value.map(_canonical).toList();
  if (value is num && !value.isFinite) throw invalid;
  return value;
}

final class PlayerSession {
  PlayerSession._(this.playerId, this._hash, this._expires);
  final String playerId;
  final List<int> _hash;
  int? _expires;
  final _requests = <String, ({String key, int version, RoomError? error})>{};
}

/// All validations and mutations are synchronous. Network I/O happens only
/// after a command has returned, so two callers cannot take the same seat.
final class RoomCoordinator {
  RoomCoordinator({
    required this._mode,
    required this.capacity,
    required String invitation,
    required String pin,
    this.config = const RealtimeConfig(),
    int Function()? clock,
    Random? gameRandom,
    RegisteredGame? game,
  }) : _plugin = game?.plugin,
       _invite = _digest(invitation),
       code = sixDigits(except: pin),
       _pin = _digest(pin),
       _gameRandom = gameRandom ?? Random.secure(),
       _clock = clock ?? _now {
    config.validate();
    if (capacity < 2 ||
        capacity > 10 ||
        invitation.length != 22 ||
        !RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
      throw const RoomError('INVALID_REQUEST');
    }
  }
  final int Function() _clock;
  final Random _gameRandom;
  final GamePlugin<Object>? _plugin;
  GameCoordinator? _game;
  void Function()? _onTimedChange;
  final _departed = <String>{};
  String? get gameId => _plugin?.metadata.id;
  bool get canStart =>
      _status == RoomStatus.waiting &&
      _plugin != null &&
      _plugin.metadata.modes.contains(mode) &&
      _seats.length >= _plugin.metadata.min &&
      _seats.length <= _plugin.metadata.max &&
      _seats.values.every((s) => s.connected && s.isReady);
  final int capacity;
  final id = secureId();
  final String code;
  final RealtimeConfig config;
  final _seats = <String, Seat>{};
  final _sessions = <String, PlayerSession>{};
  final _joins = <String>{};
  List<int>? _invite, _pin;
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

  void open({void Function()? onTimedChange}) {
    _live();
    if (_status != RoomStatus.creating) throw const RoomError('INVALID_STATE');
    _onTimedChange = onTimedChange;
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
    if (!_validInvite(token, _digest(token))) {
      throw const RoomError('INVALID_JOIN_TOKEN');
    }
  }

  bool _validInvite(String token, List<int> digest) =>
      token.length == 6 ? _same(digest, _pin!) : _same(digest, _invite!);

  void authorizeSummary(String token) {
    _live();
    final digest = _digest(token);
    if (!_validInvite(token, digest) && _findSession(digest) == null) {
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
      _clock() + config.initialConnectionWindowMs,
    );
    _version++;
    return {
      'roomId': id,
      'playerId': seat.playerId,
      'sessionToken': key,
      ...config.timing,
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
    s._expires = _clock() + config.reconnectWindowMs;
    _version++;
  }

  int _write(
    PlayerSession s,
    String requestId,
    String type,
    Json body,
    void Function() apply,
  ) {
    _active(s);
    if (!_seats[s.playerId]!.connected) throw const RoomError('INVALID_STATE');
    final key = sha256
        .convert(utf8.encode(jsonEncode([type, _canonical(body)])))
        .toString();
    final previous = s._requests[requestId];
    if (previous != null) {
      if (previous.key != key) throw const RoomError('REQUEST_ID_CONFLICT');
      if (previous.error != null) throw previous.error!;
      return previous.version;
    }
    if (s._requests.length >= 8192) throw const RoomError('SERVER_BUSY');
    try {
      apply();
    } on RoomError catch (e) {
      s._requests[requestId] = (key: key, version: version, error: e);
      rethrow;
    }
    s._requests[requestId] = (key: key, version: version, error: null);
    return version;
  }

  int ready(PlayerSession s, String requestId, bool value) =>
      _write(s, requestId, 'player.ready', {'isReady': value}, () {
        _waiting();
        final seat = _seats[s.playerId]!;
        if (seat.isReady != value) {
          seat.isReady = value;
          _version++;
        }
      });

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

  void startGame({Fields options = const {}}) {
    _waiting();
    if (!canStart) throw const RoomError('INVALID_STATE');
    try {
      _game = GameCoordinator(
        plugin: _plugin!,
        onValidated: prepare,
        matchId: secureId(),
        mode: mode,
        options: options,
        players: [
          for (final s in players) (id: s.playerId, index: s.seatIndex),
        ],
        random: _gameRandom,
        now: _clock(),
        clock: _clock,
        onDeadline: () {
          expire();
          _onTimedChange?.call();
        },
      );
    } catch (e) {
      if (_status == RoomStatus.preparing) {
        _status = RoomStatus.waiting;
        _version++;
      }
      if (e is RoomError) rethrow;
      throw RoomError(e is GameError ? e.code : 'INTERNAL_ERROR');
    }
    _commitGame();
  }

  void _commitGame() {
    final game = _game!;
    _status = game.finished
        ? RoomStatus.finished
        : game.paused
        ? RoomStatus.paused
        : RoomStatus.playing;
    _version++;
  }

  void _tick(int now) {
    while (_game?.expire(now) ?? false) {
      _commitGame();
    }
  }

  void _transition(void Function(GameCoordinator, int) apply) {
    _live();
    final game = _game;
    if (game == null) throw const RoomError('INVALID_STATE');
    final now = _clock();
    _tick(now);
    try {
      apply(game, now);
    } on GameError catch (e) {
      throw RoomError(e.code);
    }
    _commitGame();
  }

  void pause() => _transition((g, now) => g.pause(now));
  void resume() {
    expire();
    _transition((g, now) => g.resume(now));
  }

  void finish() => _transition((g, now) => g.finish(now));

  void _play(String playerId, String matchId, String phaseId, Play action) {
    if (_game?.matchId != matchId) throw const RoomError('STALE_MATCH');
    _transition((g, now) => g.play(playerId, phaseId, action, now));
  }

  int gameAction(PlayerSession s, String requestId, Json payload) =>
      _write(s, requestId, 'game.action', payload, () {
        _play(
          s.playerId,
          payload['matchId'],
          payload['phaseId'],
          Play(payload['actionType'], payload['params']),
        );
      });

  void hostPlay(String matchId, String phaseId, Play action) {
    final id = _hostPlayerId;
    if (id == null) throw const RoomError('NOT_AUTHORIZED');
    _play(id, matchId, phaseId, action);
  }

  void returnToLobby() {
    if (_status != RoomStatus.finished) throw const RoomError('INVALID_STATE');
    _game!.dispose();
    _game = null;
    _seats.removeWhere((id, _) => _departed.contains(id));
    _departed.clear();
    for (final s in _seats.values) {
      s.isReady = false;
    }
    _status = RoomStatus.waiting;
    _version++;
  }

  void kick(String playerId) {
    _waiting();
    if (!_sessions.containsKey(playerId)) {
      throw const RoomError('PLAYER_NOT_FOUND');
    }
    _remove({playerId}, _clock());
  }

  void leave(PlayerSession s) {
    _active(s);
    _remove({s.playerId}, _clock());
  }

  void _remove(Set<String> ids, int now) {
    _tick(now);
    for (final id in ids) {
      _sessions.remove(id);
      if (_game == null) {
        _seats.remove(id);
      } else {
        _seats[id]!.connected = false;
        _departed.add(id);
      }
    }
    if (_game == null) {
      _version++;
    } else {
      _game!.depart(ids, now);
      _commitGame();
    }
  }

  void expire() {
    if (_status == RoomStatus.closed) return;
    final now = _clock();
    _tick(now);
    final expired = {
      for (final s in _sessions.values)
        if (s._expires != null && s._expires! <= now) s.playerId,
    };
    if (expired.isNotEmpty) _remove(expired, now);
  }

  void close() {
    if (_status == RoomStatus.closed) return;
    _game?.dispose();
    _game = null;
    _departed.clear();
    _onTimedChange = null;
    _status = RoomStatus.closed;
    _invite = _pin = null;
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
    'gameId': gameId,
    'playerCount': _seats.length,
    'maxPlayers': capacity,
    'isLocked': locked,
  };
  Json snapshot([PlayerSession? session]) {
    if (session != null) _active(session);
    return _snapshot(session?.playerId, false);
  }

  Json hostSnapshot() => _snapshot(_hostPlayerId, true);

  Json _snapshot(String? playerId, bool host) => {
    'status': status.name,
    'gameId': gameId,
    if (_plugin != null) ...{
      'gameName': _plugin.metadata.name,
      'gameRules': _plugin.metadata.rules,
      'minPlayers': _plugin.metadata.min,
    },
    'hostMode': mode.name,
    'maxPlayers': capacity,
    'isLocked': locked,
    'players': players.map((s) => s.toJson()).toList(),
    if (_game != null) ...{
      'departedIds': _departed.toList(),
      ..._game!.project(playerId: playerId, host: host),
    } else ...{
      'matchId': null,
      'phaseId': null,
      'publicState': null,
      'privateState': null,
      'hostViewState': null,
    },
  };
}
