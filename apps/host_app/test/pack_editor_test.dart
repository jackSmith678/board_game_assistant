import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_plugins/game_plugins.dart';
import 'package:host_app/presentation/pack_editor.dart';

void main() {
  for (final original in [ContentPack.quiz(), ContentPack.words()]) {
    testWidgets(
      'edit and validate a ${original.gameId} row without changing the previous pack',
      (tester) async {
        ContentPack? saved;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    saved = await Navigator.push<ContentPack>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            PackEditor(original: original, title: '编辑'),
                      ),
                    );
                  },
                  child: const Text('进入'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('进入'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('保存全部'));
        await tester.pumpAndSettle();
        expect(saved, isNull);
        expect(find.textContaining('来源或授权说明'), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, '个人原创');
        await tester.tap(find.byType(ListTile).first);
        await tester.pumpAndSettle();
        final field = find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first;
        await tester.enterText(field, original.isQuiz ? '新题目' : '新词语');
        await tester.tap(find.text('完成'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('保存全部'));
        await tester.pumpAndSettle();
        expect(saved!.license, '个人原创');
        expect(saved!.items.length, original.items.length);
        expect(saved!.items.first, isNot(equals(original.items.first)));
        expect(original.license, '同桌原创');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
