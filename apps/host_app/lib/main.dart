import 'package:flutter/material.dart';
import 'package:game_common/game_common.dart';
import 'package:game_protocol/game_protocol.dart';

import 'infrastructure/asset_web_host.dart';
import 'presentation/home.dart';

void main() {
  final env = AppEnvironment.current;
  runApp(
    HostApp(
      check: checkBundledPlayer,
      log: (event) {
        if (env == AppEnvironment.development) debugPrint(event.name);
      },
    ),
  );
}

class HostApp extends StatelessWidget {
  const HostApp({super.key, required this.check, required this.log});
  final Future<int> Function() check;
  final AppLogger log;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '同桌',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff124d42)),
      scaffoldBackgroundColor: const Color(0xfff7f6ef),
    ),
    home: Home(check: check, log: log, protocol: protocolVersion),
  );
}
