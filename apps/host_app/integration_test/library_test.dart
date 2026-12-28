import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
    expect(lib.games, isEmpty);
    expect(lib.current, isNull);
    await lib.restore(lib.backup());
    await expectLater(lib.restore('{"backup":1}'), throwsFormatException);
    await expectLater(lib.select('missing'), throwsFormatException);
    await lib.close();
    lib = await LocalLibrary.open(path: path);
    addTearDown(lib.close);
    expect(lib.current, isNull);
    final catalog = await openDatabase(path, singleInstance: false);
    await catalog.insert('game_catalog', {
      'game_id': 'old.game',
      'game_version': '1.0.0',
      'enabled': 1,
      'metadata_json': '{}',
    });
    await catalog.close();
    final snap = <String, dynamic>{
      'matchId': 'match',
      'gameId': 'old.game',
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

    await db.insert('game_catalog', {
      'game_id': 'old.game',
      'game_version': '1.0.0',
      'enabled': 1,
      'metadata_json': '{}',
    });
    await db.insert('game_content', {
      'game_id': 'old.game',
      'game_version': '1.0.0',
      'revision': 7,
      'payload_json': '{}',
      'license': 'legacy',
    });
    await db.close();
    for (var i = 0; i < 2; i++) {
      final lib = await LocalLibrary.open(path: path);
      expect(lib.current, isNull);
      expect(lib.games, isEmpty);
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
    expect((await db.query('game_content')).single['revision'], 7);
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
