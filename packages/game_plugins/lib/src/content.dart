import 'dart:convert';

import 'package:game_core/game_core.dart';

import 'questions.dart';
import 'quiz.dart';
import 'undercover.dart';
import 'word_pairs.dart';

/// Only plain data is accepted. Local imports never register executable plugins.
final class ContentPack {
  ContentPack._(this.gameId, this.license, List<Fields> items)
    : items = List.unmodifiable(items);
  static const maxBytes = 1024 * 1024;
  final String gameId, license;
  final List<Fields> items;
  bool get isQuiz => gameId == 'quiz_original';
  Fields get json => {
    'schema': 1,
    'gameId': gameId,
    'gameVersion': '1.0.0',
    'license': license,
    'items': items,
  };

  factory ContentPack.quiz() => ContentPack.parse({
    'schema': 1,
    'gameId': 'quiz_original',
    'gameVersion': '1.0.0',
    'license': '同桌原创',
    'items': [
      for (final q in questions)
        {'prompt': q.prompt, 'choices': q.choices, 'answer': q.answer},
    ],
  });
  factory ContentPack.words() => ContentPack.parse({
    'schema': 1,
    'gameId': 'undercover_original',
    'gameVersion': '1.0.0',
    'license': '同桌原创',
    'items': [
      for (final e in wordPairs.entries)
        for (final pair in e.value)
          {
            'theme': e.key,
            'words': [pair.$1, pair.$2],
          },
    ],
  });
  static Object? read(String raw) {
    if (raw.length > maxBytes || utf8.encode(raw).length > maxBytes) {
      throw const FormatException('文件超过 1 MiB');
    }
    try {
      return jsonDecode(raw);
    } on FormatException {
      throw const FormatException('JSON 格式不正确，请检查括号和引号');
    }
  }

  factory ContentPack.decode(String raw) => ContentPack.parse(read(raw));
  factory ContentPack.parse(Object? data) {
    if (data is! Fields ||
        data.length != 5 ||
        data['schema'] is! int ||
        data['schema'] != 1 ||
        data['gameVersion'] != '1.0.0') {
      throw const FormatException('不支持的格式或游戏版本');
    }
    final game = data['gameId'], list = data['items'];
    if (game != 'quiz_original' && game != 'undercover_original') {
      throw const FormatException('未安装此游戏');
    }
    final quiz = game == 'quiz_original';
    final min = quiz ? 5 : 3;
    if (list is! List || list.length < min || list.length > 500) {
      throw FormatException('条目数应为 $min 至 500');
    }
    final seen = <String>{}, groups = <String>{};
    final items = <Fields>[];
    for (var i = 0; i < list.length; i++) {
      Never invalid(String message) =>
          throw FormatException('第 ${i + 1} 条：$message');
      final row = list[i];
      if (row is! Fields || row.length != (quiz ? 3 : 2)) invalid('字段数量不正确');
      final raw = row[quiz ? 'choices' : 'words'];
      if (raw is! List || raw.length != (quiz ? 4 : 2)) {
        invalid(quiz ? '需要四个选项' : '需要两个词');
      }
      final values = List<String>.unmodifiable(
        raw.map((v) => _text(v, quiz ? 60 : 12, '第 ${i + 1} 条内容')),
      );
      final keys = values.map((v) => v.toLowerCase()).toList()..sort();
      if (keys.toSet().length != keys.length) invalid('选项或词语重复');
      if (quiz) {
        final prompt = _text(row['prompt'], 120, '第 ${i + 1} 条题目');
        final answer = row['answer'];
        if (answer is! int || answer < 0 || answer > 3) {
          invalid('正确答案应为 0 至 3 的整数');
        }
        if (!seen.add(prompt.toLowerCase())) invalid('题目重复');
        items.add(
          Map.unmodifiable({
            'prompt': prompt,
            'choices': values,
            'answer': answer,
          }),
        );
      } else {
        final theme = row['theme'];
        if (theme is! String ||
            theme == 'all' ||
            !Undercover.themes.containsKey(theme)) {
          invalid('词库分类无效');
        }
        if (!seen.add(jsonEncode(keys))) invalid('词对重复');
        groups.add(theme);
        items.add(Map.unmodifiable({'theme': theme, 'words': values}));
      }
    }
    if (!quiz && groups.length != Undercover.themes.length - 1) {
      throw const FormatException('三个分类各需至少一对词');
    }
    return ContentPack._(
      game as String,
      _text(data['license'], 100, '来源或授权说明'),
      items,
    );
  }

  static String _text(Object? value, int limit, String label) {
    if (value is! String ||
        value.trim().isEmpty ||
        value.runes.length > limit ||
        RegExp(
          r'[\x00-\x1f\x7f-\x9f\u200B-\u200F\u2028-\u202E\u2066-\u2069\uFEFF]',
        ).hasMatch(value) ||
        String.fromCharCodes(utf8.decode(utf8.encode(value)).runes) != value) {
      throw FormatException('$label 需要 1 至 $limit 个可见字符');
    }
    return value.trim();
  }

  GamePlugin<Object> build(int revision) {
    final version = '1.0.$revision';
    if (isQuiz) {
      return Quiz(
        contentVersion: version,
        bank: List<Question>.unmodifiable(
          items.map(
            (r) => (
              prompt: r['prompt'] as String,
              choices: r['choices'] as List<String>,
              answer: r['answer'] as int,
            ),
          ),
        ),
      );
    }
    final groups = <String, List<(String, String)>>{};
    for (final r in items) {
      final w = r['words'] as List<String>;
      groups.putIfAbsent(r['theme'] as String, () => []).add((w.first, w.last));
    }
    return Undercover(
      contentVersion: version,
      pairs: Map.unmodifiable(
        groups.map(
          (k, v) => MapEntry(k, List<(String, String)>.unmodifiable(v)),
        ),
      ),
    );
  }
}
