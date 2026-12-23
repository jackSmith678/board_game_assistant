import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lan_poc/addresses.dart';
import 'package:lan_poc/lan_server.dart';

void main() {
  test('only unique Wi-Fi, hotspot and LAN IPv4 candidates survive', () {
    expect(
      candidates([
        ('utun4', '10.9.0.1'),
        ('wlan0', '192.168.0.3'),
        ('pdp_ip0', '10.20.1.8'),
        ('lo0', '127.0.0.1'),
        ('eth0', '169.254.3.3'),
        ('en0', '192.168.0.3'),
        ('bridge100', '172.20.10.1'),
        ('docker0', '172.17.0.1'),
        ('ap0', '10.0.0.1'),
        ('wlan0', '0.0.0.0'),
        ('en0', '::1'),
        ('en0', '224.0.0.1'),
        ('en0', '1.2.3.999'),
        ('rmnet_data0', '10.10.1.1'),
        ('veth2', '10.9.0.3'),
        ('eth0', '255.255.255.255'),
      ]),
      unorderedEquals(['192.168.0.3', '172.20.10.1', '10.0.0.1']),
    );
  });
  final loop = InternetAddress.loopbackIPv4;
  late LanServer server;
  late HttpClient client;
  late String base;
  final log = <String>[];
  setUp(() async {
    log.clear();
    client = HttpClient()..findProxy = (_) => 'DIRECT';
    server = LanServer({
      'index.html': utf8.encode('offline home'),
      'app.js': utf8.encode('app()'),
    }, onEvent: log.add);
    await server.start(preferred: 0, bind: loop);
    base = 'http://127.0.0.1:${server.port}';
  });
  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });
  Future<(int, String?, String)> get(String path, {String? accept}) async {
    final req = await client.getUrl(Uri.parse('$base$path'));
    if (accept != null) req.headers.set('accept', accept);
    final r = await req.close();
    return (
      r.statusCode,
      r.headers.contentType?.mimeType,
      await utf8.decodeStream(r),
    );
  }

  Future<WebSocket> connect({String? origin}) => WebSocket.connect(
    '${base.replaceFirst('http', 'ws')}/ws',
    headers: {'Origin': origin ?? base},
    customClient: client,
  );

  test(
    'stopping releases the port and an occupied preferred port falls back',
    () async {
      final port = server.port;
      expect(port, isNotNull);
      await server.stop();
      await server.stop();
      final blocker = await ServerSocket.bind(loop, port!);
      addTearDown(blocker.close);
      await server.start(preferred: port, bind: loop);
      expect(server.port, isNot(anyOf(isNull, port)));
      await server.stop();
      await blocker.close();
      await server.start(preferred: port, bind: loop);
      expect(server.port, port);
    },
  );
  test(
    'only navigation gets SPA fallback, not API or missing assets',
    () async {
      expect((await get('/')).$3, 'offline home');
      expect(await get('/app.js?v=2'), (
        200,
        'application/javascript',
        'app()',
      ));
      expect(await get('/check/nested', accept: 'text/html'), (
        200,
        'text/html',
        'offline home',
      ));
      for (final path in [
        '/api/private',
        '/missing.js',
        '/ws/missing',
        '/bad%2Fpath',
        '/bad%5Cpath',
      ]) {
        expect(
          (await get(path, accept: 'text/html')).$1,
          isNot(200),
          reason: path,
        );
      }
      final health = await get('/api/health');
      expect(jsonDecode(health.$3)['status'], 'ok');
      expect(jsonDecode(health.$3)['port'], server.port);
    },
  );
  test('numbered probes echo only to sender, close on stop and log no arbitrary content', () async {
    final a = await connect();
    final b = await connect();
    final reads = StreamIterator(a);
    const message = '{"type":"probe","seq":17}';
    a.add(message);
    expect(await reads.moveNext(), isTrue);
    expect(reads.current, message);
    expect(server.clients, 2);
    expect(log.join(), contains('#17'));
    a.add('sensitive raw input');
    expect(await reads.moveNext(), isFalse);
    expect(log.join(), isNot(contains('sensitive raw input')));
    final rest = b.toList();
    await server.stop();
    expect(await rest, isEmpty);
    expect(server.clients, 0);
  });
  test('foreign browser origins cannot open a socket', () async {
    await expectLater(
      connect(origin: 'http://invalid.example'),
      throwsA(isA<WebSocketException>()),
    );
  });
  test('oversized probes are closed without bringing down the host', () async {
    final socket = await connect();
    socket.add('X' * 4096);
    expect(await socket.toList(), isEmpty);
    expect((await get('/api/health')).$1, 200);
  });
}
