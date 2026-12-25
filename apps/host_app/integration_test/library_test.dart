import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:host_app/infrastructure/local_library.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String path;
  setUp(() async {
    path =
        '${await getDatabasesPath()}/test-${DateTime.now().microsecondsSinceEpoch}.db';
  });
  tearDown(() async {
    await deleteDatabase(path);
    final backup = File('$path.before-v2');
    if (await backup.exists()) await backup.delete();
  });
  test('empty database, file restore, atomic import, history privacy, duplicate and write error', () async {
    var lib = await LocalLibrary.open(path: path);
    final quiz = ContentPack.quiz();
    final words = ContentPack.words();
    expect(lib.games.length, 2);
    await lib.select(quiz.gameId);
    await lib.enable(words.gameId, false);
    final backup = lib.backup();
    final changed = ContentPack.parse({
      ...quiz.json,
      'license': '本机测试',
      'items': quiz.items.take(5).toList(),
    });
    await lib.install(changed);
    expect(lib.current.metadata.contentVersion, '1.0.1');
    await lib.close();
    lib = await LocalLibrary.open(path: path);
    addTearDown(lib.close);
    expect(lib.current.metadata.id, quiz.gameId);
    expect(lib.pack(quiz.gameId).items.length, 5);
    expect(lib.games.first.enabled, isFalse);
    final raw = jsonDecode(backup) as Map;
    raw['packs'][1]['items'] = [];
    await expectLater(lib.restore(jsonEncode(raw)), throwsFormatException);
    expect(lib.pack(quiz.gameId).items.length, 5);
    await lib.restore(backup);
    expect(lib.pack(quiz.gameId).items.length, quiz.items.length);
    expect(lib.current.metadata.contentVersion, '1.0.2');
    await lib.previous(quiz.gameId);
    expect(lib.pack(quiz.gameId).items.length, 5);
    final snap = <String, dynamic>{
      'matchId': 'match',
      'gameId': quiz.gameId,
      'gameVersion': '1.0.0',
      'contentVersion': '1.0.3',
      'hostMode': 'player',
      'players': [
        {'nickname': '不能存储'},
        {},
      ],
      'privateState': {'word': '不能存储'},
      'result': {
        'winnerIds': ['不能存储'],
        'best': 4,
        'spyWord': '不能存储',
      },
    };
    Future<void> write() => lib.record(snap, 'room', 1, 2, 3);
    await write();
    await write();
    final saved = await lib.history();
    expect(saved.length, 1);
    expect(jsonEncode(saved), isNot(contains('不能存储')));
    await lib.clearHistory();
    expect(await lib.history(), isEmpty);
    final db = await openDatabase(path, singleInstance: false);
    await db.execute(
      "CREATE TRIGGER disk_error BEFORE INSERT ON game_history BEGIN SELECT RAISE(ABORT, 'unavailable'); END",
    );
    await expectLater(write(), throwsA(isA<DatabaseException>()));
    expect(await db.query('room_history'), isEmpty);
    await db.close();
  });
  test('v1 migration preserves content and settings, repeat open, block future versions', () async {
    var db = await openDatabase(path, singleInstance: false);
    await LocalLibrary.createV1(db);
    await db.setVersion(1);
    final pack = ContentPack.words();
    await db.insert('game_catalog', {
      'game_id': pack.gameId,
      'game_version': '1.0.0',
      'enabled': 1,
      'metadata_json': '{}',
    });
    await db.insert('game_content', {
      'game_id': pack.gameId,
      'game_version': '1.0.0',
      'revision': 7,
      'payload_json': jsonEncode(pack.json),
      'license': pack.license,
    });
    await db.close();
    for (var i = 0; i < 2; i++) {
      final lib = await LocalLibrary.open(path: path);
      expect(lib.current.metadata.contentVersion, '1.0.7');
      await lib.close();
    }
    final before = await openDatabase(
      '$path.before-v2',
      readOnly: true,
      singleInstance: false,
    );
    expect(await before.getVersion(), 1);
    await before.close();
    db = await openDatabase(path, singleInstance: false);
    await db.setVersion(99);
    await db.close();
    await expectLater(LocalLibrary.open(path: path), throwsFormatException);
    db = await openDatabase(path, singleInstance: false);
    expect(await db.getVersion(), 99);
    await db.close();
  });
  test('migration error rolls back schema and version', () async {
    var db = await openDatabase(path, singleInstance: false);
    await LocalLibrary.createV1(db);
    await db.setVersion(1);
    await db.execute('CREATE TABLE game_history (incompatible INTEGER)');
    await db.close();
    await expectLater(
      LocalLibrary.open(path: path),
      throwsA(isA<DatabaseException>()),
    );
    db = await openDatabase(path, singleInstance: false);
    expect(await db.getVersion(), 1);
    expect(
      await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE name='room_history'",
      ),
      isEmpty,
    );
    await db.close();
  });
}
