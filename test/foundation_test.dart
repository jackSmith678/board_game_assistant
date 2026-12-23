import 'package:game_common/game_common.dart';
import 'package:game_models/game_models.dart';
import 'package:game_protocol/game_protocol.dart';
import 'package:test/test.dart';

void main() {
  test(
    'build environments are explicit and invalid input stays out of logs',
    () {
      expect(AppEnvironment.parse('production'), AppEnvironment.production);
      expect(AppEnvironment.parse('development'), AppEnvironment.development);
      expect(
        () => AppEnvironment.parse('unknown-value'),
        throwsA(
          isA<AppFailure>()
              .having((e) => e.code, 'code', FailureCode.invalidEnvironment)
              .having(
                (e) => e.toString(),
                'safe diagnostics',
                isNot(contains('unknown-value')),
              ),
        ),
      );
      final events = <AppEvent>[];
      final AppLogger logger = events.add;
      logger(AppEvent.assetsReady);
      expect(events.single, AppEvent.assetsReady);
    },
  );
  test('protocol and host modes match the documented baseline', () {
    expect(protocolVersion, 1);
    expect(HostMode.values.map((mode) => mode.name), ['player', 'spectator']);
  });
}
