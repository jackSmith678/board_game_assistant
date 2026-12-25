part of '../game_runtime.dart';

const _invalid = GameError('INVALID_ACTION');

/// A complete transition is checked before GameCoordinator commits it.
/// Projections never invoke package code during broadcasts or recovery.
final class ScriptState {
  ScriptState(this._seats, this._output);
  final Set<String> _seats;
  final Fields _output;
}

final class ScriptGame implements GamePlugin<ScriptState> {
  ScriptGame(this.metadata, this._run);
  @override
  final GameMetadata metadata;
  final Fields Function(Fields) _run;

  @override
  void validateOptions(Fields options, String contentVersion) {
    if (options.isNotEmpty || contentVersion != metadata.contentVersion) {
      throw _invalid;
    }
  }

  @override
  void validatePlayers(List<GameSeat> players, HostMode mode, Fields options) {
    if (players.length < metadata.min ||
        players.length > metadata.max ||
        !metadata.modes.contains(mode)) {
      throw _invalid;
    }
  }

  ScriptState _step(Set<String> ids, Fields input) {
    final out = _run(input);
    if (out.containsKey('error')) {
      if (out['error'] == 'NOT_YOUR_TURN') {
        throw const GameError('NOT_YOUR_TURN');
      }
      throw _invalid;
    }
    final phase = out['phase'],
        time = out['durationMs'],
        priv = out['private'],
        next = out['nextPhase'];
    if (phase is! String ||
        phase.isEmpty ||
        phase.length > 48 ||
        out['state'] is! Fields ||
        out['public'] is! Fields ||
        priv is! Fields ||
        !ids.containsAll(priv.keys) ||
        priv.values.any((e) => e is! Fields) ||
        (time != null && (time is! int || time < 1000 || time > 3600000)) ||
        (next != null && next is! bool) ||
        (out['result'] != null && out['result'] is! Fields) ||
        utf8.encode(jsonEncode(out)).length > 96 * 1024) {
      throw _invalid;
    }
    return ScriptState(ids, out);
  }

  @override
  ScriptState createInitialState(GameSetup setup) {
    try {
      final ids = setup.players.map((p) => p.id).toSet();
      final initial = _step(ids, {
        'kind': 'start',
        'players': ids.toList(),
        'mode': setup.mode.name,
        'now': setup.now,
        'seed': setup.random.nextInt(1 << 31),
      });
      if (isFinished(initial)) throw _invalid;
      return initial;
    } catch (_) {
      throw const GameError('INVALID_STATE');
    }
  }

  @override
  GameStep<ScriptState> handleAction(
    ScriptState state,
    ActionContext context,
    GameEvent event,
  ) {
    try {
      final action = switch (event) {
        Play() => {
          'kind': 'play',
          'playerId': context.playerId,
          'type': event.type,
          'params': event.params,
        },
        Departures() => {'kind': 'depart', 'ids': event.ids.toList()},
        PhaseTimeout() => {'kind': 'timeout'},
        EndMatch() => {'kind': 'end'},
      };
      final output = _step(state._seats, {
        ...action,
        'state': state._output['state'],
        'phase': context.phase,
        'now': context.now,
      });
      final next = output._output['nextPhase'] as bool? ?? true;
      if (!isFinished(output) &&
          (event is EndMatch ||
              (!next &&
                  (event is PhaseTimeout || phase(output) != context.phase)))) {
        throw _invalid;
      }
      return GameStep(output, nextPhase: next);
    } catch (error) {
      if (event is Play) {
        if (error is GameError) rethrow;
        throw _invalid;
      }
      // An internal event cannot be retried with a revoked seat or an
      // already elapsed deadline. Abort without publishing the old state.
      return GameStep(
        ScriptState(state._seats, const {
          'phase': 'aborted',
          'public': <String, Object?>{},
          'result': <String, Object?>{'aborted': true},
        }),
      );
    }
  }

  @override
  bool isFinished(ScriptState state) => state._output['result'] != null;
  @override
  String phase(ScriptState state) => state._output['phase'] as String;
  @override
  int? durationMs(ScriptState state) => state._output['durationMs'] as int?;
  @override
  Fields buildPublicState(ScriptState state) =>
      state._output['public'] as Fields;
  @override
  Fields? buildPrivateState(ScriptState state, String playerId) =>
      isFinished(state)
      ? null
      : (state._output['private'] as Fields)[playerId] as Fields?;
  @override
  Fields buildHostViewState(ScriptState state) => const {};
  @override
  Fields buildResult(ScriptState state) => state._output['result'] as Fields;
}
