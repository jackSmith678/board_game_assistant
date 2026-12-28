import 'dart:convert';
import 'dart:io';

import 'package:game_core/game_core.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:sqflite/sqflite.dart';

import 'game_package.dart';
import 'installed_games.dart';
import 'script_engine.dart';

/// Only verified installations participate in selection. Legacy rows stay intact.
final class LocalLibrary {
  LocalLibrary._(this._db);
  LocalLibrary.unavailable() : _db = null;
  final Database? _db;
  late final _store = InstalledGames(_db!.path);
  Installations _installed = {};
  bool get damagedPackages => persistent && _store.damaged;
  GamePackage? get currentGame => _installed[_selected]?.first.game;
  bool canRollback(String id) => (_installed[id]?.length ?? 0) > 1;
  Set<String> _disabled = {};
  String? _selected;
  GameRegistry _registry = GameRegistry();
  Iterable<RegisteredGame> get games => _registry.games;
  RegisteredGame? get current {
    final meta = currentGame?.metadata;
    return meta == null ? null : _registry.resolve(meta.id, meta.version);
  }

  bool get persistent => _db != null;

  static GameRegistry _build(Set<String> disabled, Installations installed) {
    final registry = GameRegistry();
    for (final versions in installed.values) {
      final game = versions.first.game;
      final m = game.metadata;
      registry.register(scriptPlugin(game));
      if (disabled.contains(m.id)) registry.setEnabled(m.id, m.version, false);
    }
    return registry;
  }

  static Future<void> createV1(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE game_catalog (
      game_id TEXT NOT NULL, game_version TEXT NOT NULL,
      enabled INTEGER NOT NULL CHECK(enabled IN (0,1)), metadata_json TEXT NOT NULL,
      PRIMARY KEY(game_id,game_version))''');
    await db.execute(
      '''CREATE TABLE game_content (
      game_id TEXT NOT NULL, game_version TEXT NOT NULL, revision INTEGER NOT NULL CHECK(revision>=0),
      payload_json TEXT NOT NULL, license TEXT NOT NULL, PRIMARY KEY(game_id,game_version,revision),
      FOREIGN KEY(game_id,game_version) REFERENCES game_catalog(game_id,game_version))''',
    );
    await db.execute(
      'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value_json TEXT NOT NULL,updated_at INTEGER NOT NULL)',
    );
  }

  static Future<void> _v2(DatabaseExecutor tx) async {
    await tx.execute(
      '''CREATE TABLE room_history (
      room_id TEXT PRIMARY KEY, created_at INTEGER NOT NULL, closed_at INTEGER)''',
    );
    await tx.execute(
      '''CREATE TABLE game_history (
      match_id TEXT PRIMARY KEY,room_id TEXT NOT NULL REFERENCES room_history(room_id),
      game_id TEXT NOT NULL,game_version TEXT NOT NULL,content_version TEXT NOT NULL,
      started_at INTEGER NOT NULL,ended_at INTEGER NOT NULL,host_mode TEXT NOT NULL,
      seats INTEGER NOT NULL,result_json TEXT NOT NULL,
      FOREIGN KEY(game_id,game_version) REFERENCES game_catalog(game_id,game_version))''',
    );
    await tx.execute(
      'CREATE INDEX history_time ON game_history(ended_at DESC)',
    );
    await tx.execute('CREATE INDEX history_room ON game_history(room_id)');
  }

  static Future<LocalLibrary> open({String? path}) async {
    final file = path ?? '${await getDatabasesPath()}/tongzhuo.db';
    Database db = await openDatabase(file, singleInstance: false);
    try {
      final version = await db.getVersion();
      if (version > 2) throw const FormatException('资料库来自较新版本，请升级应用');
      if (version == 1) {
        // Close the sole connection to flush any WAL before the byte copy.
        await db.close();
        final copy = File('$file.before-v2');
        if (!await copy.exists()) {
          final temp = await File(file).copy('${copy.path}.tmp');
          await temp.rename(copy.path);
        }
        db = await openDatabase(file, singleInstance: false);
      }
      await db.execute('PRAGMA foreign_keys=ON');
      final library = LocalLibrary._(db);
      await db.transaction((tx) async {
        if (version == 0) await createV1(tx);
        if (version < 2) {
          final counts = await _counts(tx);
          await _v2(tx);
          if (counts != await _counts(tx)) {
            throw const FormatException('资料库记录数校验失败');
          }
        }
        await library._load(tx);
        if ((await tx.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
          throw const FormatException('资料库关联校验失败');
        }
        if (version < 2) await tx.execute('PRAGMA user_version=2');
      });
      return library;
    } catch (_) {
      if (db.isOpen) await db.close();
      rethrow;
    }
  }

  static Future<String> _counts(DatabaseExecutor tx) async => jsonEncode(
    await tx.rawQuery('''
    SELECT (SELECT count(*) FROM game_catalog) games,(SELECT count(*) FROM game_content) packs,
    (SELECT count(*) FROM app_settings) settings'''),
  );

  Future<void> _load(DatabaseExecutor tx) async {
    _installed = await _store.load(tx);
    for (final row in await tx.query('game_catalog', where: 'enabled=0')) {
      final id = row['game_id'] as String;
      if (row['game_version'] == _installed[id]?.first.game.metadata.version) {
        _disabled.add(id);
      }
    }
    final settings = await tx.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['selected'],
    );
    if (settings.isNotEmpty) {
      _selected = jsonDecode(settings.first['value_json'] as String) as String?;
    }
    _selected = _choice(_selected, _installed, _disabled);
    _registry = _build(_disabled, _installed);
    await _writeCatalog(tx, _registry, _selected);
  }

  static String? _choice(
    String? preferred,
    Installations games,
    Set<String> off,
  ) => games.containsKey(preferred) && !off.contains(preferred)
      ? preferred
      : games.keys.where((id) => !off.contains(id)).firstOrNull;

  static Future<void> _writeCatalog(
    DatabaseExecutor tx,
    GameRegistry registry,
    String? selected,
  ) async {
    for (final game in registry.games) {
      final m = game.metadata;
      final values = {
        'game_id': m.id,
        'game_version': m.version,
        'enabled': game.enabled ? 1 : 0,
        'metadata_json': jsonEncode(m.manifest),
      };
      final changed = await tx.update(
        'game_catalog',
        values,
        where: 'game_id=? AND game_version=?',
        whereArgs: [m.id, m.version],
      );
      if (changed == 0) await tx.insert('game_catalog', values);
    }
    await tx.insert('app_settings', {
      'key': 'selected',
      'value_json': jsonEncode(selected),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _apply({
    String? selected,
    Set<String>? disabled,
    Installations? installed,
  }) async {
    final off = disabled ?? _disabled;
    final next = installed ?? _installed;
    final choice = _choice(selected ?? _selected, next, off);
    final registry = _build(off, next);
    await _db!.transaction((tx) async {
      await _writeCatalog(tx, registry, choice);
      if (installed != null) await InstalledGames.save(tx, installed);
    });
    _installed = next;
    _registry = registry;
    _selected = choice;
    _disabled = off;
  }

  Future<void> select(String id) async {
    if (!_installed.containsKey(id) || _disabled.contains(id)) {
      throw const FormatException('请先安装并启用游戏');
    }
    await _apply(selected: id);
  }

  Future<void> enable(String id, bool enabled) async {
    if (!_installed.containsKey(id)) throw const FormatException('游戏不存在');
    final off = {..._disabled};
    if (enabled) {
      off.remove(id);
    } else {
      off.add(id);
    }
    await _apply(disabled: off);
  }

  Future<void> installGame(GamePackage game) async {
    if (!persistent) throw const FormatException('资料库不可用');
    final id = game.metadata.id;
    final versions = _installed[id] ?? [];
    if (versions.isEmpty && _installed.length >= InstalledGames.limit) {
      throw const FormatException('已达到游戏包数量上限');
    }
    if (versions.any((v) => v.game.publisher != game.publisher)) {
      throw const FormatException('发布者不匹配');
    }
    if (versions.any((v) => v.game.metadata.version == game.metadata.version)) {
      throw const FormatException('版本已存在，可从资料库切换');
    }
    checkScript(game);
    final copy = await _store.stage(game);
    try {
      await _apply(
        selected: id,
        disabled: {..._disabled}..remove(id),
        installed: {
          ..._installed,
          id: [copy, ...versions.take(1)],
        },
      );
    } catch (_) {
      await _store.discard(copy);
      rethrow;
    }
    for (final old in versions.skip(1)) {
      await _store.discard(old);
    }
  }

  Future<void> rollbackGame(String id) async {
    if (!canRollback(id)) throw const FormatException('没有可切换的版本');
    final previous = _installed[id]!.reversed.toList();
    checkScript(previous.first.game);
    await _apply(installed: {..._installed, id: previous});
  }

  Future<void> removeGame(String id) async {
    final versions = _installed[id];
    if (versions == null) throw const FormatException('只能卸载独立游戏包');
    await _apply(
      disabled: {..._disabled}..remove(id),
      installed: {..._installed}..remove(id),
    );
    for (final old in versions) {
      await _store.discard(old);
    }
  }

  String backup() => jsonEncode({
    'backup': 2,
    'selected': _selected,
    'disabled': _disabled.toList(),
  });

  Future<void> restore(String raw) async {
    final data = jsonDecode(raw);
    if (data is! Json ||
        data['backup'] != 2 ||
        data.length != 3 ||
        !data.containsKey('selected') ||
        data['disabled'] is! List ||
        !(data['disabled'] as List).every(
          (id) => id is String && _installed.containsKey(id),
        )) {
      throw const FormatException('备份不兼容，请先安装对应游戏包');
    }
    final off = Set<String>.from(data['disabled'] as List);
    final id = data['selected'];
    if (id != null &&
        (id is! String || !_installed.containsKey(id) || off.contains(id))) {
      throw const FormatException('备份中的游戏不可用');
    }
    await _apply(selected: id as String?, disabled: off);
  }

  /// Do not serialize a result or snapshot directly. They may contain secrets.
  Future<void> record(
    Json snap,
    String room,
    int created,
    int started,
    int ended,
  ) async {
    await _db!.transaction((tx) async {
      await tx.insert('room_history', {
        'room_id': room,
        'created_at': created,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await tx.insert('game_history', {
        'match_id': snap['matchId'],
        'room_id': room,
        'game_id': snap['gameId'],
        'game_version': snap['gameVersion'],
        'content_version': snap['contentVersion'],
        'started_at': started,
        'ended_at': ended,
        'host_mode': snap['hostMode'],
        'seats': (snap['players'] as List).length,
        'result_json': '{}',
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    });
  }

  Future<void> endRoom(String room) async {
    await _db?.update(
      'room_history',
      {'closed_at': DateTime.now().millisecondsSinceEpoch},
      where: 'room_id=?',
      whereArgs: [room],
    );
  }

  Future<List<Map<String, Object?>>> history() =>
      _db!.query('game_history', orderBy: 'ended_at DESC', limit: 100);
  Future<void> clearHistory() => _db!.transaction((tx) async {
    await tx.delete('game_history');
    await tx.delete('room_history');
  });
  Future<void> close() async {
    await _db?.close();
  }
}
