import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/infrastructure/network_addresses.dart';
import 'package:host_app/infrastructure/local_http_server.dart';
import 'package:shelf/shelf.dart';

void main() {
  test(
    'IPv4 candidates keep Wi-Fi and hotspot and reject virtual interfaces',
    () {
      expect(
        candidates([
          ('lo0', '127.0.0.1'),
          ('en0', '192.168.1.2'),
          ('ap0', '192.168.1.2'),
          ('bridge100', '172.20.10.1'),
          ('utun4', '10.0.0.1'),
          ('rmnet0', '10.1.2.3'),
          ('eth0', '0.0.0.0'),
          ('eth1', '169.254.2.3'),
          ('lo', '::1'),
        ]),
        ['192.168.1.2', '172.20.10.1'],
      );
    },
  );
  test(
    'real listener falls back, guards host and origin, stops and rebinds',
    () async {
      final server = LocalHttpServer();
      final blocker = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      final port = blocker.port;
      addTearDown(blocker.close);
      addTearDown(server.stop);
      await server.start((_) => Response.ok('local'), preferred: port);
      expect(server.port, isNot(port));
      final url = 'http://127.0.0.1:${server.port}';
      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => client.close(force: true));
      Future<int> request({
        String? host,
        String? origin,
        String method = 'GET',
      }) async {
        final req = await client.openUrl(method, Uri.parse(url));
        if (host != null) req.headers.set('host', host);
        if (origin != null) req.headers.set('origin', origin);
        final res = await req.close();
        await utf8.decodeStream(res);
        return res.statusCode;
      }

      expect(await request(), 200);
      expect(await request(host: 'not-room.invalid'), 403);
      expect(await request(method: 'POST'), 403);
      expect(await request(origin: 'http://else.invalid', method: 'POST'), 403);
      expect(await request(origin: url, method: 'POST'), 200);
      await server.stop();
      await server.stop();
      await blocker.close();
      await server.start((_) => Response.ok('local'), preferred: port);
      expect(server.port, port);
    },
  );
}
