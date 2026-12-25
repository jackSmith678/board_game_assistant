import 'dart:convert';
import 'dart:io';

import 'package:game_plugins/game_plugins.dart';
import 'package:test/test.dart';

void main() {
  final bad = throwsA(isA<FormatException>());
  test('both documented JSON examples can be installed as content', () {
    final doc = File('docs/DATABASE_SCHEMA.md').readAsStringSync();
    final examples = RegExp(r'```json\s*([\s\S]+?)```').allMatches(doc);
    final packs = examples.map((m) => ContentPack.decode(m[1]!)).toList();
    expect(packs.map((p) => p.items.length), [5, 3]);
    for (final pack in packs) {
      final name = pack.isQuiz ? 'quiz' : 'words';
      final file = File('docs/GAME_RULES/examples/$name.json');
      expect(ContentPack.decode(file.readAsStringSync()).json, pack.json);
      final plugin = pack.build(1);
      plugin.validateOptions(plugin.metadata.defaults, '1.0.1');
    }
  });
  test('round trip original content, attach to selected game, keep earlier versions immutable', () {
    for (final original in [ContentPack.quiz(), ContentPack.words()]) {
      final pack = ContentPack.decode(jsonEncode(original.json));
      expect(pack.json, original.json);
      final plugin = pack.build(3);
      expect(plugin.metadata.contentVersion, '1.0.3');
      expect(plugin.metadata.id, original.gameId);
      expect(() => pack.items.clear(), throwsUnsupportedError);
    }
  });
  test('reject mismatches, malformed records and reversed duplicate pairs with a useful row number', () {
    final quiz = ContentPack.quiz().json, words = ContentPack.words().json;
    final first = (quiz['items'] as List).first as Map;
    for (final data in [
      null,
      {},
      {...quiz, 'schema': 2},
      {...quiz, 'gameVersion': '0.1.0'},
      {...quiz, 'license': '  '},
      {...quiz, 'items': []},
      {
        ...quiz,
        'items': [...quiz['items'] as List, first],
      },
      {
        ...quiz,
        'items': [
          ...quiz['items'] as List,
          {...first, 'prompt': '另一个问题', 'answer': 4},
        ],
      },
      {
        ...quiz,
        'items': [
          ...quiz['items'] as List,
          {
            ...first,
            'prompt': '新问题',
            'choices': ['1', ' 1', '2', '3'],
          },
        ],
      },
      {...quiz, 'items': List.filled(501, first)},
      {...words, 'items': []},
      {
        ...words,
        'items': [
          ...words['items'] as List,
          {
            'theme': 'daily',
            'words': ['夜灯', '台灯'],
          },
        ],
      },
      {
        ...words,
        'items': [
          ...words['items'] as List,
          {
            'theme': 'unknown',
            'words': ['甲', '乙'],
          },
        ],
      },
    ]) {
      expect(() => ContentPack.decode(jsonEncode(data)), bad);
    }
    expect(() => ContentPack.decode('truncated'), bad);
    expect(
      () => ContentPack.decode(
        jsonEncode({
          ...quiz,
          'items': [null, ...quiz['items'] as List],
        }),
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('第 1 条'),
        ),
      ),
    );
  });
}
