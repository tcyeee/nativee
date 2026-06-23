import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import 'package:nativee/settings/settings_controller.dart';
import 'package:nativee/theme/app_theme.dart';
import 'package:nativee/translation/translator.dart';
import 'package:nativee/translation_page.dart';
import 'support/fake_translator.dart';
import 'support/fake_secret_store.dart';

Future<SettingsController> _settings([AppSettings initial = const AppSettings()]) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return SettingsController(SettingsStore(prefs, FakeSecretStore()), initial: initial);
}

Future<void> _pump(WidgetTester tester, FakeTranslator t, {SettingsController? settings}) async {
  final s = settings ?? await _settings();
  await tester.pumpWidget(MaterialApp(
      theme: buildDarkTheme(), home: TranslationPage(settings: s, translatorOverride: t)));
}

/// 模拟 ⌘ + Return 触发翻译(输入框需已获得焦点)。
Future<void> _submit(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
  await tester.pump();
}

/// 模拟在输入框内按 Tab 切换翻译/IELTS 模式(输入框需已获得焦点)。
Future<void> _tab(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
}

Finder _modePillText(String text) =>
    find.descendant(of: find.byKey(const Key('modePill')), matching: find.text(text));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows loading state before model ready', (tester) async {
    final t = FakeTranslator(initial: ModelState.loading);
    await _pump(tester, t);
    await tester.pump();
    expect(find.textContaining('连接中'), findsOneWidget);
  });

  testWidgets('renders translation result', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.emit(const TranslationResult(translation: 'Hello'));
    await tester.pump();
    expect(find.text('Hello'), findsOneWidget);
    t.finish();
    await tester.pump();
  });

  testWidgets('shows error message when stream fails', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.fail('翻译失败,请重试');
    await tester.pump();
    expect(find.text('翻译失败,请重试'), findsOneWidget);
  });

  testWidgets('cmd+return triggers translation', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    expect(t.translateCount, 1);
    expect(t.lastText, '你好');
  });

  testWidgets('typing alone does not trigger translation', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump(const Duration(milliseconds: 1000));
    expect(t.translateCount, 0);
    // 换行也不再触发
    await tester.enterText(find.byType(TextField), '你好\n');
    await tester.pump(const Duration(milliseconds: 1000));
    expect(t.translateCount, 0);
  });

  testWidgets('losing focus does not trigger translation', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await tester.tap(find.byKey(const Key('openSettings')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(t.translateCount, 0);
  });

  testWidgets('re-submitting cancels in-flight generation', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    await tester.enterText(find.byType(TextField), '世界');
    await _submit(tester);
    expect(t.cancelCount, greaterThanOrEqualTo(1));
  });

  testWidgets('shows the cmd+return shortcut hint', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.pump();
    expect(find.text('⌘ + ↵'), findsOneWidget);
  });

  testWidgets('gear opens the settings page', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.tap(find.byKey(const Key('openSettings')));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
  });

  testWidgets('status bar reflects online backend + model name', (tester) async {
    final s = await _settings(AppSettings.online(
        provider: ApiProvider.custom, baseUrl: 'u', apiKey: 'k', model: 'gpt-x'));
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t, settings: s);
    expect(find.textContaining('在线 · gpt-x'), findsOneWidget);
  });

  testWidgets('no language toggle', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.pump();
    expect(find.byIcon(Icons.swap_horiz), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
  });

  group('翻译/IELTS 模式 (Tab 切换)', () {
    testWidgets('默认显示翻译模式', (tester) async {
      final t = FakeTranslator(initial: ModelState.ready);
      await _pump(tester, t);
      await tester.pump();
      expect(_modePillText('翻译模式'), findsOneWidget);
    });

    testWidgets('Tab 把模式切到 IELTS', (tester) async {
      final t = FakeTranslator(initial: ModelState.ready);
      await _pump(tester, t);
      await tester.enterText(find.byType(TextField), 'hello');
      await _tab(tester);
      expect(_modePillText('IELTS'), findsOneWidget);
      expect(_modePillText('翻译模式'), findsNothing);
    });

    testWidgets('Tab 切换后立即用新模式重跑翻译', (tester) async {
      final t = FakeTranslator(initial: ModelState.ready);
      await _pump(tester, t);
      await tester.enterText(find.byType(TextField), 'hello');
      expect(t.translateCount, 0); // 仅输入不翻译
      await _tab(tester);
      expect(t.translateCount, 1);
      expect(t.lastText, 'hello');
      expect(t.lastMode, TranslationMode.ielts);
    });

    testWidgets('⌘+↵ 用当前(默认翻译)模式', (tester) async {
      final t = FakeTranslator(initial: ModelState.ready);
      await _pump(tester, t);
      await tester.enterText(find.byType(TextField), '你好');
      await _submit(tester);
      expect(t.lastMode, TranslationMode.translate);
    });

    testWidgets('输入为空时 Tab 只切模式,不触发翻译', (tester) async {
      final t = FakeTranslator(initial: ModelState.ready);
      await _pump(tester, t);
      await tester.enterText(find.byType(TextField), 'x');
      await tester.enterText(find.byType(TextField), ''); // 清空但保留焦点
      await _tab(tester);
      expect(_modePillText('IELTS'), findsOneWidget);
      expect(t.translateCount, 0);
    });

    testWidgets('启动模式取自 settings(记住上次)', (tester) async {
      final s = await _settings(
          const AppSettings(translationMode: TranslationMode.ielts));
      final t = FakeTranslator(initial: ModelState.ready);
      await _pump(tester, t, settings: s);
      await tester.pump();
      expect(_modePillText('IELTS'), findsOneWidget);
    });
  });

  testWidgets('cmd+return flashes a "已发送" acknowledgement', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    expect(find.text('已发送 ✓'), findsOneWidget);
    expect(find.text('⌘ + ↵'), findsNothing);
  });

  testWidgets('acknowledgement clears and shortcut hint returns', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    expect(find.text('已发送 ✓'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('已发送 ✓'), findsNothing);
    expect(find.text('⌘ + ↵'), findsOneWidget);
  });

  testWidgets('empty input shows a rejection hint and does not translate',
      (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '   ');
    await _submit(tester);
    expect(find.text('请输入文字'), findsOneWidget);
    expect(t.translateCount, 0);
  });

  testWidgets('submitting before model ready shows a rejection hint', (tester) async {
    final t = FakeTranslator(initial: ModelState.loading);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    expect(find.text('模型未就绪'), findsOneWidget);
    expect(t.translateCount, 0);
  });

  testWidgets('english result renders 改写/翻译/更好的表述 sections', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school'),
      ],
      betterPhrasing: 'I walked to school.',
    ));
    await tester.pump();
    expect(find.text('改写'), findsOneWidget);
    expect(find.text('翻译'), findsOneWidget);
    expect(find.text('更好的表述'), findsOneWidget);
    expect(find.text('我去上学'), findsOneWidget);
    expect(find.text('I walked to school.'), findsOneWidget);
  });

  testWidgets('rewrite section shows strikethrough original, highlighted replacement, footnote', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school'),
      ],
    ));
    await tester.pump();

    final rich = tester.widget<RichText>(find.descendant(
      of: find.byKey(const Key('rewrite-rich')),
      matching: find.byType(RichText),
    ));
    final spans = <TextSpan>[];
    rich.text.visitChildren((s) {
      if (s is TextSpan) spans.add(s);
      return true;
    });
    expect(
      spans.any((s) =>
          s.text == 'go' && s.style?.decoration == TextDecoration.lineThrough),
      isTrue,
    );
    expect(
      spans.any((s) =>
          s.text == 'went' && s.style?.fontWeight == FontWeight.w600),
      isTrue,
    );
    expect(rich.text.toPlainText(), contains('¹'));
  });

  testWidgets('suggestions section lists numbered notes matching rewrite', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school every days');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我每天去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school every '),
        RewriteSegment.edit(original: 'days', replacement: 'day', note: 'every 后用单数'),
      ],
    ));
    await tester.pump();
    expect(find.text('建议'), findsOneWidget);
    expect(find.textContaining('go → went'), findsOneWidget);
    expect(find.textContaining('用过去式'), findsOneWidget);
    expect(find.textContaining('every 后用单数'), findsOneWidget);
    // 第二条建议以普通序号 2. 起头,与改写处同号。
    expect(find.textContaining('2. days → day'), findsOneWidget);
  });

  testWidgets('no suggestions section when rewrite has no edits', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'It is fine.');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '没问题。',
      rewriteSegments: [RewriteSegment.text('It is fine.')],
      betterPhrasing: 'It is fine.',
    ));
    await tester.pump();
    expect(find.text('建议'), findsNothing);
  });

  testWidgets('chinese result renders body without section headers', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.emit(const TranslationResult(translation: 'Hello'));
    await tester.pump();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('翻译'), findsNothing);
    expect(find.text('改写'), findsNothing);
    expect(find.text('建议'), findsNothing);
  });

  testWidgets('copy button writes the translation to the clipboard', (tester) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.emit(const TranslationResult(translation: 'Hello'));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.copy_outlined));
    await tester.pump();
    expect(clipboard, 'Hello');
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('status bar shows token count when usage present', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: 'Hello',
      usage: TokenUsage(promptTokens: 5, completionTokens: 7, totalTokens: 12),
    ));
    await tester.pump();
    expect(find.textContaining('12 tokens'), findsOneWidget);
  });

  testWidgets('IELTS 流式时未到达区块显示骨架,字段到达后逐张替换', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _tab(tester); // 切到 IELTS 并立即开始翻译
    await tester.pump();

    // 尚无任何字段:四个骨架齐全,且无真实「更好的表述」卡片。
    expect(find.byKey(const Key('skeleton-better')), findsOneWidget);
    expect(find.byKey(const Key('skeleton-rewrite')), findsOneWidget);
    expect(find.byKey(const Key('skeleton-suggestions')), findsOneWidget);
    expect(find.byKey(const Key('skeleton-translation')), findsOneWidget);
    expect(find.text('更好的表述'), findsNothing);

    // 「更好的表述」先到:卡片出现、对应骨架消失,其余骨架仍在。
    t.emit(const TranslationResult(
        translation: '', betterPhrasing: 'I attend school daily.'));
    await tester.pump();
    expect(find.text('更好的表述'), findsOneWidget);
    expect(find.text('I attend school daily.'), findsOneWidget);
    expect(find.byKey(const Key('skeleton-better')), findsNothing);
    expect(find.byKey(const Key('skeleton-rewrite')), findsOneWidget);

    // 全部到齐:骨架清空,改写/翻译卡片出现。
    t.emit(const TranslationResult(
      translation: '我去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school'),
      ],
      betterPhrasing: 'I attend school daily.',
    ));
    await tester.pump();
    expect(find.byKey(const Key('skeleton-rewrite')), findsNothing);
    expect(find.byKey(const Key('skeleton-suggestions')), findsNothing);
    expect(find.byKey(const Key('skeleton-translation')), findsNothing);
    expect(find.text('改写'), findsOneWidget);
    expect(find.text('翻译'), findsOneWidget);
  });

  testWidgets('翻译结束后未到达的字段不显示骨架也不渲染', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'Hello world');
    await _tab(tester);
    await tester.pump();
    t.emit(const TranslationResult(
        translation: '', betterPhrasing: 'Hello, world!'));
    await tester.pump();
    t.finish(); // 流结束 → isTranslating=false
    await tester.pump();

    expect(find.text('更好的表述'), findsOneWidget);
    expect(find.byKey(const Key('skeleton-rewrite')), findsNothing);
    expect(find.byKey(const Key('skeleton-suggestions')), findsNothing);
    expect(find.byKey(const Key('skeleton-translation')), findsNothing);
    expect(find.text('改写'), findsNothing);
  });

  testWidgets('IELTS 卡片顺序:更好的表述 在 改写、翻译 之前', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _tab(tester);
    t.emit(const TranslationResult(
      translation: '我去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school'),
      ],
      betterPhrasing: 'I attend school daily.',
    ));
    await tester.pump();
    final betterY = tester.getTopLeft(find.text('更好的表述')).dy;
    final rewriteY = tester.getTopLeft(find.text('改写')).dy;
    final transY = tester.getTopLeft(find.text('翻译')).dy;
    expect(betterY, lessThan(rewriteY));
    expect(rewriteY, lessThan(transY));
  });
}
