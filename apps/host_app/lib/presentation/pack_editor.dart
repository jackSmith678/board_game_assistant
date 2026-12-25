import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';
import 'package:game_plugins/game_plugins.dart';

class PackEditor extends StatefulWidget {
  const PackEditor({super.key, required this.original, required this.title});
  final ContentPack original;
  final String title;
  @override
  State<PackEditor> createState() => _PackEditorState();
}

class _PackEditorState extends State<PackEditor> {
  late final items = widget.original.items.toList();
  late final source = TextEditingController(
    text: widget.original.license == '同桌原创' ? '' : widget.original.license,
  );
  bool get quiz => widget.original.isQuiz;
  @override
  void dispose() {
    source.dispose();
    super.dispose();
  }

  Future<void> _edit([int? index]) async {
    final data = await showDialog<Fields>(
      context: context,
      builder: (_) =>
          _ItemDialog(quiz: quiz, item: index == null ? null : items[index]),
    );
    if (!mounted || data == null) return;
    setState(() {
      if (index == null) {
        items.insert(0, data);
      } else {
        items[index] = data;
      }
    });
  }

  void _save() {
    try {
      final next = ContentPack.parse({
        ...widget.original.json,
        'items': items,
        'license': source.text,
      });
      Navigator.pop(context, next);
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.title} · ${items.length} 条'),
      actions: [TextButton(onPressed: _save, child: const Text('保存全部'))],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: source,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: '内容来源与授权说明（必填）',
                hintText: '例如，个人原创或经授权改编',
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              padding: const EdgeInsets.only(bottom: 80),
              itemBuilder: (_, i) {
                final row = items[i];
                return ListTile(
                  leading: Text('${i + 1}'),
                  title: Text(
                    quiz
                        ? row['prompt'] as String
                        : (row['words'] as List).join(' · '),
                  ),
                  subtitle: Text(
                    quiz
                        ? '正确选项  ${(row['choices'] as List)[row['answer'] as int]}'
                        : Undercover.themes[row['theme']]!,
                  ),
                  onTap: () => _edit(i),
                  trailing: IconButton(
                    tooltip: '移除条目',
                    onPressed: () => setState(() => items.removeAt(i)),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add),
      label: Text(quiz ? '添加题目' : '添加词对'),
    ),
  );
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({required this.quiz, this.item});
  final bool quiz;
  final Fields? item;
  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late int answer = widget.item?['answer'] as int? ?? 0;
  late String theme = widget.item?['theme'] as String? ?? 'daily';
  late final inputs = [
    if (widget.quiz)
      TextEditingController(text: widget.item?['prompt'] as String?),
    for (var i = 0; i < (widget.quiz ? 4 : 2); i++)
      TextEditingController(
        text:
            (widget.item?[widget.quiz ? 'choices' : 'words'] as List?)?[i]
                as String?,
      ),
  ];
  @override
  void dispose() {
    for (final c in inputs) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.quiz ? '题目与选项' : '编辑词对'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < inputs.length; i++)
            TextField(
              controller: inputs[i],
              maxLength: widget.quiz ? (i == 0 ? 120 : 60) : 12,
              decoration: InputDecoration(
                labelText: widget.quiz
                    ? (i == 0 ? '题目' : '选项 $i')
                    : '词语 ${i + 1}',
                counterText: '',
              ),
            ),
          if (widget.quiz)
            DropdownButtonFormField<int>(
              initialValue: answer,
              decoration: const InputDecoration(labelText: '正确答案'),
              items: [
                for (var i = 0; i < 4; i++)
                  DropdownMenuItem(value: i, child: Text('选项 ${i + 1}')),
              ],
              onChanged: (n) => answer = n!,
            )
          else
            DropdownButtonFormField<String>(
              initialValue: theme,
              decoration: const InputDecoration(labelText: '词库分类'),
              items: [
                for (final e in Undercover.themes.entries)
                  if (e.key != 'all')
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (value) => theme = value!,
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop<Fields>(
          context,
          widget.quiz
              ? {
                  'prompt': inputs.first.text,
                  'choices': inputs.skip(1).map((c) => c.text).toList(),
                  'answer': answer,
                }
              : {'theme': theme, 'words': inputs.map((c) => c.text).toList()},
        ),
        child: const Text('完成'),
      ),
    ],
  );
}
