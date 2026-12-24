import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';

class Secrets implements GamePlugin<int> {
  Secrets({
    this.ms = 5000,
    this.api = 1,
    this.defaults = const {},
    this.assets = const {},
  });
  final int api, ms;
  final Fields defaults;
  final Set<String> assets;
  int results = 0;
  @override
  GameMetadata get metadata => GameMetadata(
    id: 'secrets',
    version: '1.0.0',
    name: '密签',
    min: 2,
    max: 4,
    minutes: 1,
    category: '测试',
    source: '原创',
    api: api,
    defaults: defaults,
    assets: assets,
  );
  @override
  void validateOptions(Fields options, String version) {
    if (options.isNotEmpty || version != '1.0.0') {
      throw const GameError('INVALID_ACTION');
    }
  }

  @override
  void validatePlayers(List<GameSeat> players, HostMode mode, Fields options) {}
  @override
  int createInitialState(GameSetup setup) => 0;
  @override
  GameStep<int> handleAction(
    int state,
    ActionContext context,
    GameEvent event,
  ) {
    if (event is Play && (context.playerId == 'b' || event.type != 'reveal')) {
      throw const GameError('INVALID_ACTION');
    }
    return GameStep(state + 1);
  }

  @override
  String phase(int state) => 'round';
  @override
  int? durationMs(int state) => ms;
  @override
  Fields buildPublicState(int state) => {'step': state};
  @override
  Fields buildPrivateState(int state, String playerId) => {
    'secret': 'only-$playerId',
  };
  @override
  Fields buildHostViewState(int state) => {'count': state};
  @override
  bool isFinished(int state) => state >= 1;
  @override
  Fields buildResult(int state) => {'settlement': ++results};
}
