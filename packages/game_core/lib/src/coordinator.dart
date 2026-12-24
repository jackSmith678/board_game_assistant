import 'dart:async';
import 'dart:math';

import 'package:game_models/game_models.dart';

import 'contracts.dart';

const _invalid = GameError('INVALID_STATE');

Object? _freeze(Object? value) => switch (value) {
  Map<String, Object?> m => Map<String, Object?>.unmodifiable(
    m.map((k, v) => MapEntry(k, _freeze(v))),
  ),
  List items => List<Object?>.unmodifiable(items.map(_freeze)),
  null || num() || bool() || String() => value,
  _ => throw const GameError('INVALID_ACTION'),
};

final class GameCoordinator {
  GameCoordinator({
    required GamePlugin<Object> plugin,
    required this.matchId,
    required List<GameSeat> players,
    required HostMode mode,
    required int now,
    required Random random,
    Fields options = const {},
    void Function()? onValidated,
    this.onDeadline,
    this.clock,
  }) : _plugin = plugin,
       _random = random,
       startedAt = now,
       updatedAt = now {
    final m = plugin.metadata;
    final seats = List<GameSeat>.unmodifiable(players);
    _active.addAll(seats.map((p) => p.id));
    if (matchId.isEmpty ||
        seats.isEmpty ||
        _active.contains('') ||
        !m.modes.contains(mode) ||
        seats.length < m.min ||
        seats.length > m.max ||
        _active.length != seats.length ||
        seats.first.index < 0 ||
        (onDeadline != null && clock == null)) {
      throw _invalid;
    }
    for (var i = 1; i < seats.length; i++) {
      if (seats[i - 1].index >= seats[i].index) throw _invalid;
    }
    final config = _freeze({...m.defaults, ...options}) as Fields;
    plugin.validateOptions(config, m.contentVersion);
    plugin.validatePlayers(seats, mode, config);
    onValidated?.call();
    _state = plugin.createInitialState((
      players: seats,
      mode: mode,
      options: config,
      contentVersion: m.contentVersion,
      random: random,
      now: now,
    ));
    _deadline = _nextDeadline(_state, now);
    _schedule();
  }

  final GamePlugin<Object> _plugin;
  final Random _random;
  final String matchId;
  final int startedAt;
  int updatedAt;
  final void Function()? onDeadline;
  final int Function()? clock;
  final _active = <String>{}, _pending = <String>{};
  late Object _state;
  Timer? _timer;
  int _serial = 1;
  int? _deadline, _remaining;
  bool _paused = false, _disposed = false;
  Fields? _result;
  String get phaseId => '$matchId-$_serial';
  bool get finished => _result != null;
  bool get paused => _paused;
  int? get deadline => _deadline;

  int? _nextDeadline(Object state, int now) {
    final length = _plugin.durationMs(state);
    if (length == null) return null;
    if (length <= 0) throw _invalid;
    return now + length;
  }

  void _schedule() {
    _timer?.cancel();
    final due = _deadline;
    if (due == null || onDeadline == null || _disposed) return;
    final delay = max(0, due - clock!());
    _timer = Timer(Duration(milliseconds: delay), () {
      if (_disposed || _deadline != due) return;
      if (clock!() < due) {
        _schedule();
        return;
      }
      onDeadline!();
    });
  }

  void _requireLive() {
    if (_disposed || finished) throw _invalid;
  }

  void _apply(
    GameEvent event,
    int now, {
    String? playerId,
    bool resuming = false,
  }) {
    final step = _plugin.handleAction(_state, (
      playerId: playerId,
      phase: _plugin.phase(_state),
      phaseId: phaseId,
      now: now,
      random: _random,
    ), event);
    final done = _plugin.isFinished(step.state);
    if (event is EndMatch && !done) throw _invalid;
    if (event is PhaseTimeout && !step.nextPhase && !done) throw _invalid;
    final result = done
        ? _freeze(_plugin.buildResult(step.state)) as Fields
        : null;
    int? due;
    if (!done) {
      if (step.nextPhase) {
        due = _nextDeadline(step.state, now);
      } else {
        due = resuming ? _resumedDeadline(now) : _deadline;
      }
    }
    _state = step.state;
    _result = result;
    _deadline = due;
    updatedAt = now;
    if (done || step.nextPhase || resuming) _serial++;
    if (done || resuming) {
      _paused = false;
      _remaining = null;
      _pending.clear();
    }
    _schedule();
  }

  void play(String playerId, String expectedPhase, Play action, int now) {
    _requireLive();
    if (_paused) throw _invalid;
    if (!_active.contains(playerId)) throw const GameError('NOT_AUTHORIZED');
    if (expectedPhase != phaseId || (_deadline != null && now >= _deadline!)) {
      throw const GameError('INVALID_PHASE');
    }
    _apply(action, now, playerId: playerId);
  }

  /// Run one elapsed turn. A delayed callback must not extend later turns.
  bool expire(int now) {
    if (_disposed || _deadline == null || now < _deadline!) return false;
    _apply(const PhaseTimeout(), _deadline!);
    return true;
  }

  void pause(int now) {
    _requireLive();
    if (_paused || (_deadline != null && now >= _deadline!)) throw _invalid;
    _remaining = _deadline == null ? null : _deadline! - now;
    _deadline = null;
    _paused = true;
    updatedAt = now;
    _schedule();
  }

  int? _resumedDeadline(int now) =>
      _remaining == null ? null : now + _remaining!;

  void resume(int now) {
    _requireLive();
    if (!_paused) throw _invalid;
    if (_pending.isNotEmpty) {
      // Validate queued exits against the paused state before committing the
      // new phase, clearing the queue or starting another timer.
      _apply(Departures(Set.unmodifiable(_pending)), now, resuming: true);
      return;
    }
    _paused = false;
    updatedAt = now;
    _serial++;
    _deadline = _resumedDeadline(now);
    _remaining = null;
    _schedule();
  }

  void depart(Set<String> ids, int now) {
    final leaving = _active.intersection(ids);
    if (_disposed || finished || leaving.isEmpty) return;
    if (_paused) {
      _pending.addAll(leaving);
    } else {
      _apply(Departures(Set.unmodifiable(leaving)), now);
    }
    _active.removeAll(leaving);
  }

  void finish(int now) {
    _requireLive();
    _apply(const EndMatch(), now);
  }

  Fields project({String? playerId, bool host = false}) {
    if (_disposed) throw _invalid;
    return {
      'matchId': matchId,
      'phaseId': phaseId,
      'phase': _plugin.phase(_state),
      'gameVersion': _plugin.metadata.version,
      'contentVersion': _plugin.metadata.contentVersion,
      'deadline': _deadline,
      'remainingMs': _remaining,
      'publicState': _plugin.buildPublicState(_state),
      'privateState':
          !finished && playerId != null && _active.contains(playerId)
          ? _plugin.buildPrivateState(_state, playerId)
          : null,
      'hostViewState': host ? _plugin.buildHostViewState(_state) : null,
      'result': _result,
    };
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
