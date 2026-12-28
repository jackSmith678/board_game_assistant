import 'package:flutter_test/flutter_test.dart';
import 'package:game_models/game_models.dart';
import 'package:host_app/application/host_controller.dart';

void main() {
  test('no game never opens a listener', () async {
    final c = HostController(
      lookup: () async => fail('unexpected network access'),
    );
    addTearDown(c.dispose);
    await c.create(HostMode.player, 6);
    expect(c.server, isNull);
    expect(c.problem, contains('导入'));
  });
}
