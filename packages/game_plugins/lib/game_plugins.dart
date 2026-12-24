/// Only validated, locally installed plugins can be selected for a room.
library;

import 'package:game_core/game_core.dart';

export 'src/undercover.dart' show Undercover;

final class RegisteredGame {
  const RegisteredGame._(this.plugin);
  final GamePlugin<Object> plugin;
}

final class GameRegistry {
  GameRegistry({Set<String> assets = const {}})
    : _assets = Set.unmodifiable(assets);
  final Set<String> _assets;
  final _plugins = <(String, String), RegisteredGame>{};
  RegisteredGame register(GamePlugin<Object> plugin) {
    final m = plugin.metadata;
    final key = (m.id, m.version);
    if (_plugins.containsKey(key) ||
        m.api != 1 ||
        !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(m.id) ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(m.version) ||
        m.min < 1 ||
        m.max < m.min ||
        m.max > 10 ||
        m.modes.isEmpty ||
        m.minutes <= 0 ||
        m.name.isEmpty ||
        m.source.isEmpty ||
        !_assets.containsAll(m.assets)) {
      throw const GameError('INVALID_STATE');
    }
    plugin.validateOptions(m.defaults, m.contentVersion);
    return _plugins[key] = RegisteredGame._(plugin);
  }

  RegisteredGame resolve(String id, String version) =>
      _plugins[(id, version)] ?? (throw const GameError('INVALID_STATE'));
}
