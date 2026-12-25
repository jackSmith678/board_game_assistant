import 'dart:convert';
import 'dart:io';

import 'package:game_plugins/game_plugins.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:sqflite/sqflite.dart';

import 'game_package.dart';
import 'installed_games.dart';
import 'script_engine.dart';

/// Content JSON and signed games are independent installation paths.
final class LocalLibrary {
  LocalLibrary._(this._db);
  LocalLibrary.builtin() : _db = null;
  final Database? _db;
  late final _store = InstalledGames(_db!.path);
  Installations _installed = {};
  bool get damagedPackages => persistent && _store.damaged;
  GamePackage? get currentGame => _installed[_selected]?.first.game;
  bool external(String id) => _installed.containsKey(id);
  bool canRollback(String id) => (_installed[id]?.length ?? 0) > 1;
  Set<String> get _all => {..._ids, ..._installed.keys};
  static const _version = '1.0.0';
  static final _originals = [ContentPack.words(), ContentPack.quiz()];
  static final _ids = _originals.map((e) => e.gameId).toSet();
  Map<String, ContentPack> _packs = {for (final p in _originals) p.gameId: p};
  Map<String, int> _revisions = {};
  Set<String> _disabled = {};
  String _selected = _originals.first.gameId;
  late GameRegistry _registry = _build(
    _packs,
    _revisions,
    _disabled,
    _installed,
  );
  Iterable<RegisteredGame> get games => _registry.games;
  RegisteredGame get current =>
      _registry.resolve(_selected, currentGame?.metadata.version ?? _version);
  bool get persistent => _db != null;
  ContentPack pack(String id) => _packs[id]!;
  bool hasPrevious(String id) => (_revisions[id] ?? 0) > 0;

  static GameRegistry _build(
    Map<String, ContentPack> packs,
    Map<String, int> revisions,
    Set<String> disabled,
    Installations installed,
  ) {
    final registry = GameRegistry();
    for (final id in _ids) {
      final p = packs[id]!;
      if (p.gameId != id) throw const FormatException('内容与游戏不匹配');
      registry.register(p.build(revisions[id] ?? 0));
      if (disabled.contains(id)) registry.setEnabled(id, _version, false);
    }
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
      if (_all.contains(id) &&
          row['game_version'] ==
              (_installed[id]?.first.game.metadata.version ?? _version)) {
        _disabled.add(id);
      }
    }
    for (final id in _ids) {
      final rows = await _rows(tx, id);
      if (rows.isEmpty) continue;
      _packs[id] = ContentPack.decode(rows.first['payload_json'] as String);
      _revisions[id] = rows.first['revision'] as int;
    }
    final settings = await tx.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['selected'],
    );
    if (settings.isNotEmpty) {
      _selected = jsonDecode(settings.first['value_json'] as String) as String;
    }
    if (!_all.contains(_selected) || _disabled.contains(_selected)) {
      _selected = _ids.firstWhere(
        (id) => !_disabled.contains(id),
        orElse: () => throw const FormatException('没有已启用的游戏'),
      );
    }
    _registry = _build(_packs, _revisions, _disabled, _installed);
    await _writeCatalog(tx, _registry, _selected);
    for (final id in _ids) {
      if (!_revisions.containsKey(id)) await _insert(tx, _packs[id]!, 0);
    }
  }

  static Future<List<Map<String, Object?>>> _rows(
    DatabaseExecutor db,
    String id,
  ) => db.query(
    'game_content',
    where: 'game_id=? AND game_version=?',
    whereArgs: [id, _version],
    orderBy: 'revision DESC',
    limit: 2,
  );

  static Future<void> _writeCatalog(
    DatabaseExecutor tx,
    GameRegistry registry,
    String selected,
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

  static Future<void> _insert(
    DatabaseExecutor tx,
    ContentPack pack,
    int revision,
  ) async {
    await tx.insert('game_content', {
      'game_id': pack.gameId,
      'game_version': _version,
      'revision': revision,
      'payload_json': jsonEncode(pack.json),
      'license': pack.license,
    });
  }

  Future<void> _apply({
    String? selected,
    Set<String>? disabled,
    List<ContentPack> changes = const [],
    Installations? installed,
  }) async {
    final choice = selected ?? _selected, off = disabled ?? _disabled;
    final next = installed ?? _installed;
    final ids = {..._ids, ...next.keys};
    if (!ids.contains(choice) ||
        off.contains(choice) ||
        !ids.containsAll(off) ||
        _ids.every(off.contains)) {
      throw const FormatException('请至少保留一款启用的内置游戏');
    }
    final packs = {..._packs}, revisions = {..._revisions};
    for (final pack in changes) {
      packs[pack.gameId] = pack;
      revisions[pack.gameId] = (revisions[pack.gameId] ?? 0) + 1;
    }
    final registry = _build(packs, revisions, off, next);
    if (_db == null && changes.isNotEmpty) {
      throw const FormatException('资料库不可用，无法保存内容');
    }
    await _db?.transaction((tx) async {
      await _writeCatalog(tx, registry, choice);
      if (installed != null) await InstalledGames.save(tx, installed);
      for (final pack in changes) {
        final revision = revisions[pack.gameId]!;
        await _insert(tx, pack, revision);
        await tx.delete(
          'game_content',
          where: 'game_id=? AND game_version=? AND revision<?',
          whereArgs: [pack.gameId, _version, revision - 1],
        );
      }
    });
    _installed = next;
    _registry = registry;
    _selected = choice;
    _disabled = off;
    _revisions = revisions;
    _packs = packs;
  }

  Future<void> select(String id) => _apply(selected: id);
  Future<void> enable(String id, bool enabled) async {
    if (!_all.contains(id)) throw const FormatException('游戏不存在');
    final off = {..._disabled};
    if (enabled) {
      off.remove(id);
    } else {
      off.add(id);
    }
    await _apply(
      disabled: off,
      selected: off.contains(_selected)
          ? _all.where((g) => !off.contains(g)).firstOrNull
          : _selected,
    );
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
      selected: _selected == id ? _builtinChoice : _selected,
      disabled: {..._disabled}..remove(id),
      installed: {..._installed}..remove(id),
    );
    for (final old in versions) {
      await _store.discard(old);
    }
  }

  String get _builtinChoice => _ids.contains(_selected)
      ? _selected
      : _ids.firstWhere((id) => !_disabled.contains(id));
  Future<void> install(ContentPack pack) => _apply(changes: [pack]);
  Future<void> reset(String id) =>
      install(_originals.singleWhere((p) => p.gameId == id));
  Future<void> previous(String id) async {
    final rows = await _rows(_db!, id);
    if (rows.length < 2) throw const FormatException('没有可恢复的上一版');
    await install(ContentPack.decode(rows.last['payload_json'] as String));
  }

  String backup() => jsonEncode({
    'backup': 1,
    'selected': _builtinChoice,
    'disabled': _disabled.where(_ids.contains).toList(),
    'packs': _packs.values.map((p) => p.json).toList(),
  });
  Future<void> restore(String raw) async {
    final data = ContentPack.read(raw);
    if (data is! Json ||
        data.length != 4 ||
        data['backup'] is! int ||
        data['backup'] != 1 ||
        data['packs'] is! List ||
        data['packs'].length != _ids.length ||
        !_ids.contains(data['selected']) ||
        data['disabled'] is! List ||
        !(data['disabled'] as List).every(_ids.contains)) {
      throw const FormatException('备份格式或版本不兼容');
    }
    final packs = (data['packs'] as List).map(ContentPack.parse).toList();
    if (packs.map((p) => p.gameId).toSet().length != _ids.length) {
      throw const FormatException('备份中的游戏重复');
    }
    await _apply(
      changes: packs,
      selected: data['selected'],
      disabled: {
        ...Set<String>.from(data['disabled']),
        ..._disabled.where(external),
      },
    );
  }

  /// Do not serialize a result or snapshot directly. They may contain secrets.
  Future<void> record(
    Json snap,
    String room,
    int created,
    int started,
    int ended,
  ) async {
    final result = snap['result'] as Json;
    final winner = result['winner'];
    final summary = !_ids.contains(snap['gameId'])
        ? <String, Object?>{}
        : {
            if (['spy', 'civilian', 'draw', 'aborted'].contains(winner))
              'outcome': winner
            else if (result['best'] is int && result['winnerIds'] is List) ...{
              'best': result['best'] as int,
              'leaders': (result['winnerIds'] as List).length,
            },
          };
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
        'result_json': jsonEncode(summary),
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
