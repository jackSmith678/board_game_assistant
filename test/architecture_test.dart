import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('the workspace declares all shared libraries and keeps them pure', () {
    final workspace =
        loadYaml(File('pubspec.yaml').readAsStringSync())['workspace'] as List;
    const names = {
      'game_core',
      'game_runtime',
      'game_common',
      'game_models',
      'game_protocol',
    };
    expect(
      workspace,
      unorderedEquals([
        'apps/host_app',
        for (final name in names) 'packages/$name',
      ]),
    );
    for (final name in names) {
      final pkg = Directory('packages/$name');
      final spec = loadYaml(
        File('${pkg.path}/pubspec.yaml').readAsStringSync(),
      );
      expect(spec['name'], name);
      final deps = (spec['dependencies'] as Map?)?.keys ?? [];
      expect(deps, everyElement(isIn(names)), reason: name);
      final dir = Directory('${pkg.path}/lib');
      expect(File('${dir.path}/$name.dart').existsSync(), isTrue);
      for (final file
          in dir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final text = file.readAsStringSync();
        final directives = RegExp(
          r'''(?:import|export|part)\s+['"]([^'"]+)['"]''',
        );
        for (final match in directives.allMatches(text)) {
          final uri = match[1]!;
          if (uri.startsWith('package:')) {
            expect(
              deps,
              contains(Uri.parse(uri).pathSegments.first),
              reason: uri,
            );
          } else if (uri.startsWith('dart:')) {
            expect(
              uri,
              isIn([
                'dart:core',
                'dart:async',
                'dart:collection',
                'dart:convert',
                'dart:math',
                'dart:typed_data',
              ]),
              reason: uri,
            );
          } else {
            expect(
              file.absolute.uri.resolve(uri).toString(),
              startsWith(dir.absolute.uri.toString()),
              reason: uri,
            );
          }
        }
      }
    }
  });
  test(
    'platform ships only the generic player and no game registry entries',
    () {
      final host = loadYaml(
        File('apps/host_app/pubspec.yaml').readAsStringSync(),
      );
      expect(host['dependencies'], isNot(contains('game_plugins')));
      expect(
        host['flutter']['assets'],
        everyElement(startsWith('assets/player_web/')),
      );
      for (final path in ['apps/host_app/lib', 'apps/player_web/src']) {
        for (final file in Directory(
          path,
        ).listSync(recursive: true).whereType<File>()) {
          if (!RegExp(r'\.(dart|ts|vue)$').hasMatch(file.path)) continue;
          expect(
            file.readAsStringSync(),
            isNot(
              matches(
                RegExp(
                  r'game_plugins|undercover_original|quiz_original|number_guess|demo\.relay|assets/examples/',
                ),
              ),
            ),
            reason: file.path,
          );
        }
      }
    },
  );
  test('the Flutter build and player have matching semantic versions', () {
    final host = loadYaml(
      File('apps/host_app/pubspec.yaml').readAsStringSync(),
    );
    final web = jsonDecode(
      File('apps/player_web/package.json').readAsStringSync(),
    );
    expect(host['version'], matches(r'^\d+\.\d+\.\d+\+\d+$'));
    expect(host['version'].split('+').first, web['version']);
  });
}
