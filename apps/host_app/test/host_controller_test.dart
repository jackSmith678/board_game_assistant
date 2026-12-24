import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_models/game_models.dart';
import 'package:host_app/application/host_controller.dart';
import 'package:host_app/infrastructure/asset_web_host.dart';

void main() {
  test('no address fails without publishing, refresh only changes URL and close invalidates invitation', () async {
    var ips = <String>[];
    final events = <bool>[];
    final c = HostController(
      lookup: () async => ips,
      awake: (on) async => events.add(on),
      load: () async => AssetWebHost({
        'index.html': utf8.encode('<script src="/local.js"></script>'),
        'local.js': [1],
      }),
    );
    addTearDown(c.dispose);
    await c.create(HostMode.player, 6);
    expect(c.problem, isNotNull);
    expect(c.server, isNull);
    expect(c.invitation, isNull);
    ips = ['10.1.1.1', '10.1.1.2'];
    await c.create(HostMode.player, 6);
    expect(c.server!.room.players.length, 1);
    final link = Uri.parse(c.invitation!);
    expect(link.host, ips.first);
    expect(link.fragment, startsWith('join='));
    expect(link.query, isEmpty);
    expect(link.fragment, isNot(contains(c.server!.room.hostPlayerId!)));
    c.select(ips.last);
    expect(Uri.parse(c.invitation!).host, ips.last);
    ips = [];
    await c.refresh();
    expect(c.invitation, isNull);
    ips = ['192.168.1.3'];
    await c.refresh();
    expect(Uri.parse(c.invitation!).fragment, link.fragment);
    expect(Uri.parse(c.invitation!).host, ips.single);
    await c.close();
    expect(events.last, isFalse);
    expect(c.invitation, isNull);
    expect(c.server, isNull);
  });
}
