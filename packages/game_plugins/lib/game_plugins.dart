/// Only validated, locally installed plugins can be selected for a room.
library;

import 'package:game_core/game_core.dart';

export 'src/content.dart' show ContentPack;
export 'src/undercover.dart' show Undercover;
export 'src/quiz.dart' show Quiz;
export 'src/questions.dart' show Question, questions;

final class RegisteredGame {
  RegisteredGame._(this.plugin);
  GameMetadata get metadata => plugin.metadata;
  bool _enabled = true;
  bool get enabled => _enabled;
  final GamePlugin<Object> plugin;
}

final class GameRegistry {
  GameRegistry({Set<String> assets = const {}})
    : _assets = Set.unmodifiable(assets);
  final Set<String> _assets;
  final _plugins = <(String, String), RegisteredGame>{};
  Iterable<RegisteredGame> get games => _plugins.values;
  void setEnabled(String id, String version, bool enabled) {
    final game = _plugins[(id, version)];
    if (game == null) throw const GameError('INVALID_STATE');
    game._enabled = enabled;
  }

  RegisteredGame register(GamePlugin<Object> plugin) {
    final m = plugin.metadata;
    final key = (m.id, m.version);
    if (_plugins.containsKey(key) ||
        m.api != 1 ||
        !RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$').hasMatch(m.id) ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(m.version) ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(m.contentVersion) ||
        m.category.trim().isEmpty ||
        m.options.length != m.defaults.length ||
        m.options.entries.any(
          (e) =>
              e.key.isEmpty ||
              e.value.label.trim().isEmpty ||
              !e.value.choices.containsKey(m.defaults[e.key]) ||
              e.value.choices.values.any((v) => v.trim().isEmpty),
        ) ||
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

  RegisteredGame resolve(String id, String version) {
    final game = _plugins[(id, version)];
    if (game == null || !game.enabled) throw const GameError('INVALID_STATE');
    return game;
  }
}
