import 'dart:math';

import 'package:game_models/game_models.dart';

typedef Fields = Map<String, Object?>;
typedef GameSeat = ({String id, int index});

final class GameError implements Exception {
  const GameError(this.code);
  final String code;
}

final class ChoiceOption {
  const ChoiceOption(this.label, this.choices);
  final String label;
  final Map<String, String> choices;
}

final class GameMetadata {
  const GameMetadata({
    required this.id,
    required this.version,
    required this.name,
    required this.min,
    required this.max,
    required this.minutes,
    required this.category,
    required this.source,
    this.api = 1,
    this.rules = '',
    this.options = const {},
    this.contentVersion = '1.0.0',
    this.defaults = const {},
    this.assets = const {},
    this.modes = const {HostMode.player, HostMode.spectator},
    this.reconnect = true,
  });
  final String id, version, name, category, source, contentVersion;
  final int min, max, minutes, api;
  final String rules;
  final Map<String, ChoiceOption> options;
  final Fields defaults;
  Fields get manifest => {
    'gameId': id,
    'gameVersion': version,
    'contentVersion': contentVersion,
    'api': api,
    'name': name,
    'category': category,
    'source': source,
    'rules': rules,
    'minPlayers': min,
    'maxPlayers': max,
    'minutes': minutes,
    'modes': modes.map((m) => m.name).toList(),
    'reconnect': reconnect,
    'assets': assets.toList(),
    'defaults': defaults,
    'options': {
      for (final e in options.entries)
        e.key: {
          'type': 'choice',
          'label': e.value.label,
          'choices': e.value.choices,
        },
    },
  };
  final Set<String> assets;
  final Set<HostMode> modes;
  final bool reconnect;
}

typedef GameSetup = ({
  List<GameSeat> players,
  HostMode mode,
  Fields options,
  String contentVersion,
  Random random,
  int now,
});
typedef ActionContext = ({
  String? playerId,
  String phase,
  String phaseId,
  int now,
  Random random,
});

sealed class GameEvent {
  const GameEvent();
}

/// The only event constructible from a player's wire message.
final class Play extends GameEvent {
  const Play(this.type, this.params);
  final String type;
  final Fields params;
}

final class PhaseTimeout extends GameEvent {
  const PhaseTimeout();
}

final class Departures extends GameEvent {
  const Departures(this.ids);
  final Set<String> ids;
}

final class EndMatch extends GameEvent {
  const EndMatch();
}

/// A successful transition. Non-turn actions can preserve the current deadline.
final class GameStep<S extends Object> {
  const GameStep(this.state, {this.nextPhase = true});
  final S state;
  final bool nextPhase;
}

/// States must be immutable. Reject a command by throwing GameError before
/// returning a new state. Only the three projections and result leave the engine.
abstract interface class GamePlugin<S extends Object> {
  GameMetadata get metadata;
  void validateOptions(Fields options, String contentVersion);
  void validatePlayers(List<GameSeat> players, HostMode mode, Fields options);
  S createInitialState(GameSetup setup);
  GameStep<S> handleAction(S state, ActionContext context, GameEvent event);
  String phase(S state);
  int? durationMs(S state);
  Fields buildPublicState(S state);
  Fields? buildPrivateState(S state, String playerId);
  Fields buildHostViewState(S state);
  bool isFinished(S state);
  Fields buildResult(S state);
}
