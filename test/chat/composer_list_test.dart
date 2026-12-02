import 'package:bao_markdown/bao_markdown.dart';
import 'package:baocode/chat/chat_session.dart';
import 'package:baocode/chat/composer/composer.dart';
import 'package:baocode/chat/composer/list_numbering.dart';
import 'package:baocode/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// [before] edited into [after], its numbers then written.
String renumber(String before, String after) {
  var text = after;
  for (final edit in renumberedLists(before, after).reversed) {
    text = text.replaceRange(edit.start, edit.end, edit.text);
  }
  return text;
}

void main() {
  group('renumberedLists', () {
    test('an item taken away from the middle', () {
      expect(renumber('1. a\n2. b\n3. c', '1. a\n3. c'), '1. a\n2. c');
    });

    test('the first item taken away: the list starts where it did', () {
      expect(renumber('1. a\n2. b\n3. c', '2. b\n3. c'), '1. b\n2. c');
      expect(renumber('5. a\n6. b', '6. b'), '5. b');
    });

    test('an item added, typed or pasted', () {
      expect(
        renumber('1. a\n2. b\n3. c', '1. a\n2. b\n3. \n3. c'),
        '1. a\n2. b\n3. \n4. c',
      );
      expect(
        renumber('1. a\n2. b', '1. a\n1. x\n1. y\n2. b'),
        '1. a\n2. x\n3. y\n4. b',
      );
    });

    test('lines moved', () {
      expect(
        renumber('1. a\n2. b\n3. c', '1. a\n3. c\n2. b'),
        '1. a\n2. c\n3. b',
      );
    });

    test('what is nested, blank lines between, and each nested list its '
        'own', () {
      expect(
        renumber(
          '1. a\n   more\n2. b\n   1. x\n   2. y\n   3. z\n\n3. c',
          '1. a\n   more\n2. b\n   1. x\n   3. z\n\n3. c',
        ),
        '1. a\n   more\n2. b\n   1. x\n   2. z\n\n3. c',
      );
      expect(renumber('1. a\n2. b\n\n3. c', '1. a\n\n3. c'), '1. a\n\n2. c');
    });

    test('a list ends at a line not in it; another delimiter is another '
        'list; a fence\'s lines are code', () {
      expect(
        renumber('1. a\n2. b\ntext\n5. c', '1. a\ntext\n5. c'),
        '1. a\ntext\n5. c',
      );
      expect(renumber('1. a\n2. b\n1) c', '1. a\n1) c'), '1. a\n1) c');
      const code = '```\n1. a\n3. b\n```';
      expect(renumber('$code\n', code), code);
    });

    test('lists left as they were are not touched', () {
      expect(renumberedLists('1. a\n1. b', '1. a\n1. b'), isEmpty);
      expect(renumberedLists('x', 'x\n1. a\n2. b'), isEmpty);
    });
  });

  Future<MarkdownController> pumpComposer(
    WidgetTester tester,
    String text,
    int caret,
  ) async {
    final session = ChatSession(historyCount: 0);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ChatComposer(session: session, draft: session.draft),
        ),
      ),
    );
    await tester.pump();
    final editor = tester.widget<MarkdownEditor>(find.byType(MarkdownEditor));
    editor.focusNode!.requestFocus();
    await tester.pump();
    editor.controller
      ..replace(0, 0, text, selection: TextSelection.collapsed(offset: caret))
      ..breakUndo();
    await tester.pump();
    return editor.controller;
  }

  Future<void> newLine(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
  }

  testWidgets('a new item numbers the rest on, the caret after it', (
    tester,
  ) async {
    const text = '1. one\n2. two\n3. three';
    final controller = await pumpComposer(tester, text, 13);
    await newLine(tester);
    expect(controller.text, '1. one\n2. two\n3. \n4. three');
    expect(controller.selection.baseOffset, 17);
  });

  testWidgets('an item deleted numbers the rest again, undone at once', (
    tester,
  ) async {
    const text = '1. one\n2. two\n3. three';
    final controller = await pumpComposer(tester, text, 0);
    controller.replace(6, 13, '');
    await tester.pump();
    expect(controller.text, '1. one\n2. three');
    controller.undo();
    await tester.pump();
    expect(controller.text, text);
  });
}
