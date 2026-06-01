import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:better_express/translation/translator.dart';
import 'package:better_express/translation_page.dart';
import 'support/fake_translator.dart';

Future<void> _pump(WidgetTester tester, FakeTranslator t) =>
    tester.pumpWidget(MaterialApp(home: TranslationPage(translator: t)));

void main() {
  testWidgets('shows loading state before model ready', (tester) async {
    final t = FakeTranslator(initial: ModelState.loading);
    await _pump(tester, t);
    await tester.pump();
    expect(find.textContaining('正在加载模型'), findsOneWidget);
  });

  testWidgets('renders streamed chunks incrementally', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump(const Duration(milliseconds: 900)); // 过防抖
    t.emit('Hel');
    await tester.pump();
    expect(find.text('Hel'), findsOneWidget);
    t.emit('lo');
    await tester.pump();
    expect(find.text('Hello'), findsOneWidget);
    t.finish();
    await tester.pump();
  });

  testWidgets('shows error message when stream fails', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump(const Duration(milliseconds: 900));
    t.fail('翻译失败,请重试');
    await tester.pump();
    expect(find.text('翻译失败,请重试'), findsOneWidget);
  });

  testWidgets('new input cancels in-flight generation', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump(const Duration(milliseconds: 900));
    await tester.enterText(find.byType(TextField), '世界');
    await tester.pump(const Duration(milliseconds: 900));
    expect(t.cancelCount, greaterThanOrEqualTo(1));
  });
}
