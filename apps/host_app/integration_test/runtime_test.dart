import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';
import 'package:host_app/domain/room_coordinator.dart';
import 'package:host_app/infrastructure/asset_web_host.dart';
import 'package:host_app/infrastructure/game_package.dart';
import 'package:host_app/infrastructure/lobby_server.dart';
import 'package:host_app/infrastructure/local_library.dart';
import 'package:host_app/infrastructure/script_engine.dart';
import 'package:host_app/presentation/package_board.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  test('QuickJS isolates state, blocks fetch, interrupts loops and still runs the next command', () {
    expect(
      () => executeRule('function step(){while(true){}}', {}),
      throwsA(isA<GameError>()),
    );
    const js =
        'function step(e){globalThis.n=(globalThis.n||0)+1;return {n,net:typeof fetch,v:e.v}}';
    for (var i = 0; i < 2; i++) {
      expect(executeRule(js, {'v': 'a"你好'}), {
        'n': 1,
        'net': 'undefined',
        'v': 'a"你好',
      });
    }
  });
  test('signed game survives restart, plays through the room, isolates assets and preserves settings', () async {
    final path =
        '${await getDatabasesPath()}/sdk-${DateTime.now().microsecondsSinceEpoch}.db';
    var lib = await LocalLibrary.open(path: path);
    addTearDown(() async {
      await lib.close();
      await deleteDatabase(path);
      final dir = Directory('$path.games');
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final backup = lib.backup();
    final relay = await GamePackage.decode(fixtureBytes());
    await lib.installGame(relay);
    await expectLater(lib.installGame(relay), throwsFormatException);
    await lib.close();
    lib = await LocalLibrary.open(path: path);
    expect(lib.games.length, 1);
    expect(lib.current!.metadata.id, relay.metadata.id);
    final active = lib.backup();
    await lib.enable(relay.metadata.id, false);
    expect(lib.current, isNull);
    await lib.close();
    lib = await LocalLibrary.open(path: path);
    expect(lib.current, isNull);
    await lib.restore(active);
    expect(lib.currentGame?.metadata.id, relay.metadata.id);
    final room = RoomCoordinator(
      mode: HostMode.player,
      capacity: 2,
      invitation: secureId(),
      pin: '000042',
      game: lib.current,
    );
    final server = LobbyServer(
      room,
      await AssetWebHost.load(rootBundle),
      onChanged: () {},
      gameHtml: lib.currentGame?.html,
    );
    await server.start(['127.0.0.1'], preferred: 0);
    addTearDown(server.stop);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    for (final file in [
      'index.html',
      'server/main.js',
      'manifest.json',
      'signature.ed25519',
    ]) {
      final response = await (await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/game/$file'),
      )).close();
      expect(response.statusCode, file == 'index.html' ? 200 : 404);
      final data = await response.transform(utf8.decoder).join();
      expect(data, isNot(contains('function step(')));
      if (file == 'index.html') {
        expect(data, contains('击掌'));
        expect(
          response.headers.value('content-security-policy'),
          contains('sandbox allow-scripts'),
        );
      }
    }
    final s = room.session(
      room.join('000042', room.id, 'join', '同伴', 'leaf')['sessionToken'],
    );
    room.connect(s);
    room.ready(s, 'ready', true);
    server.hostReady(true);
    server.startGame();
    final before = room.hostSnapshot();
    expect(before['privateState'], {'canTap': true});
    expect(room.snapshot(s)['privateState'], isNull);
    server.hostPlay(
      before['matchId'],
      before['phaseId'],
      const Play('tap', {}),
    );
    final after = room.snapshot(s);
    expect(after['privateState'], {'canTap': true});
    room.gameAction(s, 'tap', {
      'matchId': after['matchId'],
      'phaseId': after['phaseId'],
      'actionType': 'tap',
      'params': <String, Object?>{},
    });
    expect(room.status, RoomStatus.finished);
    await lib.record(room.hostSnapshot(), 'room', 1, 2, 3);
    await server.stop();
    await lib.restore(backup);
    expect(lib.games.length, 1);
    await lib.removeGame('demo.relay');
    expect(lib.games.length, 0);
    expect(lib.current, isNull);
    await lib.close();
    lib = await LocalLibrary.open(path: path);
    expect(lib.games, isEmpty);
    expect(lib.current, isNull);
    expect(await lib.history(), hasLength(1));
    expect((await lib.history()).single['result_json'], '{}');
  });

  // An independent file supplied by the test runner, outside the app assets.
  const update = String.fromEnvironment('RELAY_UPDATE');
  test(
    'failed install is atomic, rollback survives reopen and damaged versions fall back',
    () async {
      final path =
          '${await getDatabasesPath()}/versions-${DateTime.now().microsecondsSinceEpoch}.db';
      var lib = await LocalLibrary.open(path: path);
      final dir = Directory('$path.games');
      addTearDown(() async {
        await lib.close();
        await deleteDatabase(path);
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final first = await GamePackage.decode(fixtureBytes());
      final second = await GamePackage.decode(base64Decode(update));
      final id = first.metadata.id;
      await lib.installGame(first);
      final db = await openDatabase(path, singleInstance: false);
      try {
        await db.execute(
          "CREATE TRIGGER full_disk BEFORE INSERT ON app_settings WHEN NEW.key='gamePackages' BEGIN SELECT RAISE(ABORT,'full'); END",
        );
        await expectLater(
          lib.installGame(second),
          throwsA(isA<DatabaseException>()),
        );
        expect(lib.current!.metadata.version, '1.0.0');
        expect(await dir.list().length, 1);
        await db.execute('DROP TRIGGER full_disk');
      } finally {
        await db.close();
      }
      await lib.installGame(second);
      expect(lib.current!.metadata.version, '1.0.1');
      expect(lib.currentGame!.html, contains('击掌接力 · 传棒'));
      await lib.rollbackGame(id);
      await lib.close();
      lib = await LocalLibrary.open(path: path);
      expect(lib.current!.metadata.version, '1.0.0');
      await lib.rollbackGame(id);
      expect(lib.current!.metadata.version, '1.0.1');
      await lib.close();
      await for (final version in dir.list()) {
        final manifest = jsonDecode(
          await File('${version.path}/manifest.json').readAsString(),
        );
        if (manifest['version'] == '1.0.1') {
          await File('${version.path}/server/main.js').writeAsString('damaged');
        }
      }
      lib = await LocalLibrary.open(path: path);
      expect(lib.damagedPackages, isTrue);
      expect(lib.current!.metadata.version, '1.0.0');
      expect(lib.canRollback(id), isFalse);
    },
    skip: update.isEmpty
        ? 'Supply games/relay-1.0.1.zip as RELAY_UPDATE, see docs/game_sdk.md'
        : false,
  );

  testWidgets(
    'native WebView renders the shared HTML and only plays for a participating host',
    (tester) async {
      final relay = await GamePackage.decode(fixtureBytes());
      final plays = <Play>[];
      Future<void> render(String status) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PackageBoard(
                html: relay.html,
                me: 'a',
                onPlay: plays.add,
                snapshot: {
                  'matchId': 'm',
                  'phaseId': 'p',
                  'status': status,
                  'hostMode': 'player',
                  'players': [
                    {'playerId': 'a', 'nickname': '我'},
                  ],
                  'privateState': {'canTap': true},
                  'publicState': {'total': 2, 'count': 0, 'current': 'a'},
                  if (status == 'finished') 'result': {'aborted': false},
                },
              ),
            ),
          ),
        );
      }

      await render('playing');
      for (
        int i = 0;
        i < 100 && find.byType(WebViewWidget).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final web = tester
          .widget<WebViewWidget>(find.byType(WebViewWidget))
          .platform
          .params
          .controller;
      Future<void> title(String expected) async {
        String actual = '';
        for (int i = 0; i < 80; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          actual = (await web.runJavaScriptReturningResult(
            "document.querySelector('h1')?.textContent || 'loading'",
          )).toString();
          if (actual.contains(expected)) return;
        }
        fail('Expected $expected, received $actual');
      }

      await title('轮到你击掌');
      await web.runJavaScript("document.querySelector('button').click()");
      for (int i = 0; i < 20 && plays.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(plays.single.type, 'tap');
      await render('finished');
      await title('全员接力成功');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
