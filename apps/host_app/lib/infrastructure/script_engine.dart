import 'dart:convert';
import 'dart:math';

import 'package:flutter_qjs_next/flutter_qjs_next.dart';
import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:game_runtime/game_runtime.dart';

import 'game_package.dart';

/// Fresh runtime per command: failed commands cannot leave JS globals behind.
Fields executeRule(String source, Fields input) {
  JsLogger.enabled = false;
  final engine = createJsRuntime(
    callTimeout: const Duration(milliseconds: 100),
    stackSize: 256 * 1024,
    memoryLimit: 8 * 1024 * 1024,
    autoExecutePendingJobs: false,
    hostPromiseRejectionHandler: (_) {},
  );
  try {
    final data = jsonEncode(jsonEncode(input));
    final raw = engine.eval('''
    (() => {
      "use strict";
      for (const k of ['console','setTimeout','setInterval','queueMicrotask','sendMessage']) {
        Object.defineProperty(globalThis,k,{value:undefined});
      }
      $source
      return JSON.stringify(step(JSON.parse($data)));
    })()
    ''');
    if (raw is! String || raw.length > 96 * 1024) {
      throw const GameError('INVALID_ACTION');
    }
    return jsonDecode(raw) as Fields;
  } catch (_) {
    throw const GameError('INVALID_ACTION');
  } finally {
    engine.dispose();
  }
}

ScriptGame scriptPlugin(GamePackage game) {
  final source = game.server;
  return ScriptGame(game.metadata, (input) => executeRule(source, input));
}

void checkScript(GamePackage game) {
  final plugin = scriptPlugin(game);
  try {
    for (final mode in HostMode.values) {
      final match = GameCoordinator(
        plugin: plugin,
        matchId: 'check',
        players: [
          for (var i = 0; i < game.metadata.min; i++) (id: 'seat$i', index: i),
        ],
        mode: mode,
        now: 0,
        random: Random(1),
      );
      match.dispose();
    }
  } catch (_) {
    throw const FormatException('游戏规则初始化失败，已保留现有版本');
  }
}
