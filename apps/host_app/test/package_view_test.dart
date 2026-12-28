import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/infrastructure/local_library.dart';
import 'package:host_app/presentation/library_page.dart';
import 'package:host_app/presentation/package_board.dart';

void main() {
  testWidgets('the library offers local and HTTPS package installation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LibraryPage(library: LocalLibrary.unavailable())),
    );
    expect(find.text('导入 ZIP'), findsOneWidget);
    expect(find.text('通过链接安装'), findsOneWidget);
  });
  test('host bridge cannot claim another player, issue admin commands or replay stale phases', () {
    final view = {
      'matchId': 'm',
      'phaseId': 'p',
      'status': 'playing',
      'hostMode': 'player',
      'hostViewState': {'hidden': 1},
      'sessionToken': 'secret',
    };
    final msg = {
      'kind': 'play',
      'matchId': 'm',
      'phaseId': 'p',
      'type': 'tap',
      'params': {},
    };
    expect(readGameAction(jsonEncode(msg), view)?.type, 'tap');
    for (final patch in [
      {'phaseId': 'stale'},
      {'matchId': 'stale'},
      {
        'params': {'playerId': 'x'},
      },
      {'kind': 'pause'},
      {'type': ''},
    ]) {
      expect(readGameAction(jsonEncode({...msg, ...patch}), view), isNull);
    }
    expect(
      readGameAction(jsonEncode(msg), {...view, 'hostMode': 'spectator'}),
      isNull,
    );
    expect(readGameAction('malformed', view), isNull);
    final payload = gameSnapshot(view, 'p');
    expect(payload, isNot(contains('hostViewState')));
    expect(payload, isNot(contains('sessionToken')));
  });
}
