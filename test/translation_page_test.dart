import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import 'package:nativee/settings/settings_controller.dart';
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
  await tester.pumpWidget(MaterialApp(home: TranslationPage(settings: s, translatorOverride: t)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  testWidgets('gear opens the settings page', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.tap(find.byKey(const Key('openSettings')));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
  });

  testWidgets('status bar reflects online backend + model name', (tester) async {
    final s = await _settings(const AppSettings(
      backend: TranslationBackend.online,
      online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'gpt-x'),
    ));
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t, settings: s);
    expect(find.textContaining('在线 · gpt-x'), findsOneWidget);
  });

  testWidgets('no language toggle; shows auto-detect hint', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.pump();
    expect(find.byIcon(Icons.swap_horiz), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(find.textContaining('自动检测'), findsOneWidget);
  });
}
